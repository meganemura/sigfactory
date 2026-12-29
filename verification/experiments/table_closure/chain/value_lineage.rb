# frozen_string_literal: true

require_relative "origin_limits"

module Chain
  class ValueLineage
    SOURCES = %i[literal constructor input library application].freeze

    def self.classify(edges,origins,fees)
      values = edges.reject { |e| fees.include?(e.source) }
      return [:join] if values.size > 1
      return [:unknown,:review] if values.size != edges.size
      edge = values.first
      return [:unknown,:absent] unless edge
      if edge.stop
        return [:constructor,:unknown] if edge.stop == :external_constructor
        return [:application,:container] if edge.stop == :container
        return [:unknown,edge.stop]
      end
      if edge.literal
        return [:constructor] if edge.requires.include?(:ordinary_new)
        return [:library] if edge.requires.include?(:result_coverage) || edge.requires.include?(:join_string)
        return [:literal]
      end
      case edge.source
      when /^external:/
        owner = JSON.parse(edge.source.delete_prefix("external:")).first
        kind = origins[edge.source]
        return [:input] if %i[attributes associations current query].include?(kind) ||
          owner == ["::ActionController::StrongParameters",false,"params"]
        return [:unknown,:external] if !kind || kind == :unresolved
        return [kind == :application ? :application : :library]
      when /^[pvm]:/
        [:forward,edge.source]
      else
        [:unknown,:unmapped]
      end
    end

    def self.groups(row,origins)
      graph,ids,_,fees,missing = row
      ids.grep_v(/^m:.*#initialize$/).to_h do |id|
        [id,missing.include?(id) ? [:unknown,:missing] : classify(graph.rows.fetch(id,[]),origins,fees)]
      end
    end

    def self.report(groups)
      cells = groups.flat_map(&:values)
      p total: cells.size, classes: cells.map(&:first).tally
      p unknown: cells.select { _1.first == :unknown }.map(&:last).tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  origins = Chain::OriginLimits.groups(data,pairs.map(&:last))
  Chain::ValueLineage.report(data.zip(origins).map { |row,index| Chain::ValueLineage.groups(row,index) })
end
