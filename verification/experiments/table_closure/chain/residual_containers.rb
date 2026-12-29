# frozen_string_literal: true

require_relative "residual_blocks"

module Chain
  class ResidualContainers < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      start = graph.rows.fetch(target,[]).size
      result = super
      if Prism::ArrayNode === expr || Prism::HashNode === expr
        @containers ||= {}.compare_by_identity
        graph.rows.fetch(target).drop(start).each { |e| @containers[e] ||= expr if e.stop == :container }
      end
      result
    end

    def container(edge) = @containers.fetch(edge)

    def self.leaves(node)
      case node
      when Prism::ArrayNode,Prism::HashNode
        return [:empty] if node.elements.empty?
        node.elements.flat_map { |child| leaves(child) }
      when Prism::AssocNode then leaves(node.key) + leaves(node.value)
      when Prism::SplatNode,Prism::AssocSplatNode then [:splat]
      when Prism::CallNode then [:call]
      else [BasePremises.tags(node) ? :literal : :unknown]
      end
    end

    def self.report(pairs,projects = pairs.map(&:last))
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :container }
        nodes = edges.map do |key,j,_|
          edge = data[i].first.rows.fetch(key).reject { |e| e.kind == :gate }.fetch(j)
          scans[i].container(edge)
        end
        shapes = nodes.map(&:type).uniq
        kinds = nodes.flat_map { |n| leaves(n) }
        kind = %i[splat call unknown empty literal].find { |s| kinds.include?(s) }
        groups[[shapes.one? ? shapes.first : :mixed,kind]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::ResidualContainers.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
