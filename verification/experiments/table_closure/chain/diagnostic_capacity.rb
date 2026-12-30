# frozen_string_literal: true

require_relative "product_capacity"

module Chain
  # Diagnostics identify where to look, never a type or a transfer.
  module DiagnosticCapacity
    def self.index(model,product)
      data = Slots.without_db(JSON.parse(File.read(File.join(product,".sigfactory/results.json"))),product)
      slots = Slots.slots(data).to_h { |s| [Slots.id(s),s] }
      model.targets.filter_map do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        kind,reason = Slots.read(slots.fetch(id).reason)
        if kind == :name
          [id,:named]
        elsif reason.start_with?("argument the checker typed untyped")
          [id,:argument]
        end
      end.to_h
    end

    def self.report(models,projects)
      raise "snapshot mismatch" unless models.size == projects.size
      groups = models.zip(projects).map { |m,path| index(m,path) }
      %i[named argument].to_h do |kind|
        count = 0
        trials = models.zip(groups).map do |m,group|
          graph = Graph.new
          graph.rows.merge!(m.graph.rows)
          prices = m.prices.dup
          group.each do |id,label|
            next unless label == kind
            key = kind == :named ? id : id.split("(").first
            fee = "review:capacity:" + key
            graph.rows[id] = []
            graph.add(id,:capacity,literal: :optimistic)
            graph.add(id,:gate,source: fee)
            graph.add(fee,:review,stop: :outside) unless prices.key?(fee)
            prices[fee] = :review
            count += 1
          end
          copy = m.dup
          copy.instance_variable_set(:@graph,graph)
          copy.instance_variable_set(:@prices,prices)
          copy.instance_variable_set(:@requirements,nil)
          copy
        end
        [kind,ProductCapacity.report(trials).merge(rows: count)]
      end
    end
  end
end
