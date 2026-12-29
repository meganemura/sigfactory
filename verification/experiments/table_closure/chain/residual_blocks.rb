# frozen_string_literal: true

require_relative "complex_ancestry"
require_relative "residual_origins"
require_relative "base_premises"

module Chain
  class ResidualBlocks < ComplexAncestry
    def call_for(edge) = @calls.fetch(edge)

    def self.classify(call)
      return :safe if call.safe_navigation?
      return :writer if call.attribute_write?
      return :forward unless Prism::BlockNode === call.block
      body = call.block.body
      return :empty unless body
      parts = ResponseRoute.nodes(body)
      return :control if parts.any? { |node| %i[return_node break_node next_node redo_node retry_node].include?(node.type) }
      return :literal if BasePremises.tags(body)
      tail = body.body.last if Prism::StatementsNode === body
      case tail
      when Prism::CallNode then :call
      when Prism::LocalVariableReadNode then :local
      when Prism::ArrayNode,Prism::HashNode then :container
      else :other end
    end

    def self.report(pairs,projects = pairs.map(&:last))
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :complex_call }
        calls = edges.map do |key,j,_|
          edge = data[i].first.rows.fetch(key).reject { |e| e.kind == :gate }.fetch(j)
          scans[i].call_for(edge)
        end
        kinds = calls.map { |call| classify(call) }.uniq
        groups[kinds.one? ? kinds.first : :mixed] << [i,id]
        yield i,id,calls if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

Chain::ResidualBlocks.report(ARGV.each_slice(2).to_a) if $PROGRAM_NAME == __FILE__
