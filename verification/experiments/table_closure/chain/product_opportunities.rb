# frozen_string_literal: true

require_relative "product_baseline"

module Chain
  # Capacity of a complete implementation. Unlike the forced-input
  # experiment, the affected destinations here would have to be PROVED.
  # The placeholder models potential capacity only, never a result type.
  module ProductOpportunities
    GROUPS = {
      call_chains: %i[call_result receiver],
      binding: %i[parameter_shape argument_shape],
      expression_flow: %i[local_binding control_flow expression memoization complex_store container]
    }.freeze

    def self.relax(model,kinds)
      copy = model.dup
      graph = Graph.new
      changed = 0
      model.graph.rows.each do |id,edges|
        blockers = edges.filter_map(&:stop)
        if model.targets.include?(id) && !model.missing.include?(id) &&
            !blockers.empty? && (blockers - kinds).empty?
          graph.add(id,:capacity,literal: :optimistic)
          changed += 1
        else
          graph.rows[id] = edges
        end
      end
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      [copy,changed]
    end

    def self.bounds(models,budget: 393)
      _,base, = ProductBaseline.measure(models,budget: budget)
      GROUPS.transform_values do |kinds|
        trials,counts = models.map { |m| relax(m,kinds) }.transpose
        _,possible, = ProductBaseline.measure(trials,budget: budget)
        {rows: counts.sum, ceiling: possible.size, gain: possible.size-base.size}
      end
    end
  end
end

module Chain
  module ProductOpportunities
    # Separate calls depending on a named external root from those
    # needing another source. Relabel only the stop in a temporary graph.
    def self.next_bounds(models,sites,budget: 393)
      raise "snapshot mismatch" unless models.size == sites.size
      split = models.zip(sites).map do |model,paths|
        graph = Graph.new
        model.graph.rows.each do |id,edges|
          external = paths.fetch(id,[]).any? { |site| site && site.first.first&.start_with?("external:") }
          graph.rows[id] = edges.map do |e|
            if GROUPS.fetch(:call_chains).include?(e.stop)
              e.with(stop: external ? :external_root : :other_root)
            else
              e
            end
          end
        end
        m = model.dup
        m.instance_variable_set(:@graph,graph)
        m.instance_variable_set(:@requirements,nil)
        m
      end
      baseline = ProductBaseline.measure(models,budget: budget)[1].size
      {external: %i[external_root external_constructor external_call],
       other: [:other_root], binding: GROUPS.fetch(:binding)}.transform_values do |kinds|
        trials,counts = split.map { |m| relax(m,kinds) }.transpose
        total = ProductBaseline.measure(trials,budget: budget)[1].size
        {rows: counts.sum, ceiling: total, gain: total - baseline}
      end
    end
  end
end
