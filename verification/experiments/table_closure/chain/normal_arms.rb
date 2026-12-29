# frozen_string_literal: true

require_relative "result_guards"
require_relative "allocation_pool"

module Chain
  class NormalArms
    FALSEY = Set["nil","false"].freeze
    UNKNOWN = Set[:unknown,"nil","false"].freeze

    def self.tags(node)
      return Set["nil"] unless node
      case node
      when Prism::StatementsNode then tags(node.body.last)
      when Prism::ParenthesesNode then tags(node.body)
      when Prism::ElseNode then tags(node.statements)
      when Prism::AndNode, Prism::OrNode
        left = tags(node.left)
        stop = Prism::AndNode === node ? left & FALSEY : left - FALSEY
        stop == left ? stop : stop | tags(node.right)
      when Prism::IfNode, Prism::UnlessNode
        test = tags(node.predicate)
        alternative = Prism::IfNode === node ? node.subsequent : node.else_clause
        yes,no = Prism::IfNode === node ? [node.statements,alternative] : [alternative,node.statements]
        (test.subset?(FALSEY) ? Set.new : tags(yes)) | (test.intersect?(FALSEY) ? tags(no) : Set.new)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then tags(node.value)
      when Prism::TrueNode then Set["true"]
      when Prism::FalseNode then Set["false"]
      when Prism::NilNode then Set["nil"]
      else
        klass = AllocationPool::LITERALS[node.type]
        klass ? Set["::#{klass}"] : UNKNOWN
      end
    end

    def self.classify(types,node)
      allowed = types.include?("bool") ? types | %w[true false] : types
      possible = tags(node)
      return :open if possible.include?(:unknown)
      possible.subset?(allowed) ? :covered : :outside
    end

    def self.report(data,pairs)
      rows = data.flat_map.with_index do |row,i|
        table = GuardTable.new(row).solve
        scan = ResultGuards.new
        eligible = scan.eligible(pairs[i].first,table)
        scan.defs.filter_map do |key,nodes|
          id = scan.method_id(key)
          next unless eligible.include?(id)
          [classify(table.values[id],nodes.first.body),nodes.first.body.body.last.type]
        end
      end
      p rows.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::NormalArms.report(data,pairs)
end
