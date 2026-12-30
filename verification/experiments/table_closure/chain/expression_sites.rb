# frozen_string_literal: true

require_relative "memo_sources"
require_relative "product_opportunities"

module Chain
  class ExpressionSites < MemoSources
    def edge(target,kind,key,expr,requires = [])
      first = graph.rows.fetch(target,[]).size
      result = super
      @locations_by_edge ||= {}.compare_by_identity
      graph.rows.fetch(target,[]).drop(first).each do |e|
        next unless expr && (ProductOpportunities::GROUPS[:expression_flow] + %i[external_call external_constructor complex_call receiver]).include?(e.stop)
        @locations_by_edge[e] ||= [key,expr.type,expr.location.start_offset,expr.location.end_offset]
      end
      result
    end

    def self.collect_sites(root,project)
      mapped = nil
      gather(root,project,extend_contracts: true) do |scan,raw,_,_|
        mapped = raw.rows.transform_values do |edges|
          edges.filter_map { |e| [e,scan.position(e)] if e.stop }
        end
      end
      mapped
    end

    def position(e) = @locations_by_edge[e]
  end
end
