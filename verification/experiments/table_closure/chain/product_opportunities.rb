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
