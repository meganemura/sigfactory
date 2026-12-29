# frozen_string_literal: true

require_relative "residual_blocks"

module Chain
  class ResidualExpressions < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      start = graph.rows.fetch(target,[]).size
      result = super
      if expr
        @expressions ||= {}.compare_by_identity
        graph.rows.fetch(target).drop(start).each { |e| @expressions[e] ||= expr if e.stop == :expression }
      end
      result
    end

    def expression(edge) = @expressions.fetch(edge)


    def self.tags(node)
      case node
      when Prism::StatementsNode then tags(node.body.last)
      when Prism::ParenthesesNode then tags(node.body)
      when Prism::ElseNode then tags(node.statements)
      when Prism::CaseNode
        merge_tags(node.conditions.map(&:statements) + [node.else_clause])
      when Prism::RescueModifierNode then merge_tags([node.expression,node.rescue_expression])
      when Prism::NumberedReferenceReadNode then nil
      else BasePremises.tags(node) end
    end

    def self.merge_tags(nodes)
      arms = nodes.map { |node| tags(node) }
      arms.reduce(Set.new,:|) if arms.all?
    end

    def self.report(pairs,projects = pairs.map(&:last))
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      candidates = Set.new
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :expression }
        nodes = edges.map do |key,j,_|
          edge = data[i].first.rows.fetch(key).reject { |e| e.kind == :gate }.fetch(j)
          scans[i].expression(edge)
        end
        shapes = nodes.map(&:type).uniq
        candidates << [i,id] if merge_tags(nodes)
        groups[shapes.one? ? shapes.first : :mixed] << [i,id]
        yield i,id,nodes if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p CohortCurve.counts(candidates,masks)
    end
  end
end

Chain::ResidualExpressions.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
