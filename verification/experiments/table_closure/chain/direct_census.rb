# frozen_string_literal: true

require_relative "expression_flow"
require_relative "paid_limits"

module Chain
  class DirectCensus < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      before = graph.rows.fetch(target,[]).size
      result = super
      @sites ||= {}.compare_by_identity
      graph.rows.fetch(target,[]).drop(before).each do |edge|
        @sites[edge] ||= [key,expr] if edge.stop
      end
      result
    end

    def self.rows(row)
      graph,ids,_,_,missing = row
      model = Minimum.new(graph)
      targets = (ids-missing).to_set & model.inputs.keys
      (targets & model.forced).to_h { |id| [id,graph.rows.fetch(id).select(&:stop)] }
    end

    def describe(edge)
      key,expr = @sites[edge]
      return [edge.stop] unless expr
      loc = expr.location
      base = [edge.stop,expr.type,[loc.start_offset,loc.end_offset]]
      return base unless Prism::CallNode === expr
      [*base,expr.name.to_s,origin(expr,key),!!expr.block,expr.receiver&.type]
    end
  end
end
