# frozen_string_literal: true

require_relative "product_opportunities"

module Chain
  module ProductCapacity
    # Both approaches require paid evidence on each newly linked row.
    # Allow one charge per target even when several sends need checking.
    # For formal parameters share the existing coverage charge by method.
    def self.next_bounds(models)
      {dispatch: %i[call_result receiver complex_call external_call external_constructor],
       entry: %i[parameter_shape argument_shape no_visible_call]}.map do |kind,kinds|
        count = 0
        charges = 0
        trials = models.map do |m|
          graph = Graph.new
          graph.rows.merge!(m.graph.rows)
          prices = m.prices.dup
          m.targets.each do |id|
            next if m.missing.include?(id)
            stops = graph.rows.fetch(id,[]).filter_map(&:stop)
            next if stops.empty? || !(stops-kinds).empty?
            key = kind == :dispatch ? id : id.split("(").first
            token = "review:capacity:" + key
            count += 1
            prices[token] = :review
            graph.rows[id] = []
            graph.add(id,:capacity,literal: :optimistic)
            graph.add(id,:gate,source: token)
            graph.add(token,:review,stop: :outside) unless graph.rows.key?(token)
          end
          charges += prices.size-m.prices.size
          copy = m.dup
          copy.instance_variable_set(:@graph,graph)
          copy.instance_variable_set(:@prices,prices)
          copy.instance_variable_set(:@requirements,nil)
          copy
        end
        [kind,report(trials).merge(rows: count,charges: charges)]
      end.to_h
    end

    # Intersect alternative supports per target. If a target is omitted,
    # the union can shrink by at most the size of its intersection. Count
    # even shared fees as fully saved on each omission, an optimistic bound.
    def self.bound(families,budget:)
      raise ArgumentError if budget.negative?
      mandatory = families.reject(&:empty?).map { |paths| paths.reduce(:&) }
      union = mandatory.reduce(Set.new,:|).size
      deficit = union - budget
      omitted = 0
      mandatory.map(&:size).sort.reverse_each do |n|
        break unless deficit.positive?
        omitted += 1
        deficit -= n
      end
      {possible: mandatory.size, mandatory: union, omitted: omitted, ceiling: mandatory.size - omitted}
    end

    def self.report(models,budget: 393)
      families = models.each_with_index.flat_map do |m,i|
        m.requirements.values.map { |paths| paths.map { |s| s.map { |k| [i,k] }.to_set } }
      end
      bound(families,budget: budget-models.size)
    end

    # Use the existing coverage fee once per method. Relax every
    # producer and every other check. The placeholder never reaches
    # the baseline or a concrete type report.
    def self.entries(model)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      matched = 0
      model.targets.each do |id|
        next if model.missing.include?(id)
        next unless graph.rows.fetch(id,[]).any? { |e| e.stop == :no_visible_call }
        owner,method = id.delete_prefix("p:").split("(",2).first.split("#",2)
        raise "unexpected parameter" unless method
        name = method.start_with?("self.") ? "." + method.delete_prefix("self.") : "#" + method
        fee = "review:entry:" + JSON.generate([:coverage,"m:#{owner}#{name}"])
        prices[fee] = :review
        graph.rows[id] = []
        graph.add(id,:capacity,literal: :optimistic)
        graph.add(id,:gate,source: fee)
        graph.add(fee,:review,stop: :outside) unless graph.rows.key?(fee)
        matched += 1
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      [copy,matched,prices.size-model.prices.size]
    end
  end
end
