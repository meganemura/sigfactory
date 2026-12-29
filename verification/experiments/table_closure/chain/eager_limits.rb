# frozen_string_literal: true

require_relative "normal_limits"

module Chain
  class EagerLimits < NormalLimits
    # Conservative evaluation prefix. Stop before a statement with
    # nonlocal control or exception handling. Never enter a block.
    def self.required(body)
      return [] unless body.is_a?(Prism::StatementsNode)
      calls = []
      body.body.each do |stmt|
        transfers = %i[return_node retry_node rescue_node rescue_modifier_node ensure_node break_node next_node redo_node]
        break if ResponseRoute.nodes(stmt).any? { transfers.include?(_1.type) }
        visit(stmt,calls)
      end
      calls
    end

    def self.visit(node,calls)
      case node
      when Prism::CallNode
        visit(node.receiver,calls)
        return if node.safe_navigation?
        visit(node.arguments,calls)
        calls << node
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode
        visit(node.predicate,calls)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        visit(node.value,calls)
      when Prism::AndNode, Prism::OrNode
        visit(node.left,calls)
      when Prism::ArrayNode, Prism::HashNode, Prism::AssocNode, Prism::KeywordHashNode,
           Prism::ArgumentsNode, Prism::StatementsNode, Prism::ParenthesesNode,
           Prism::EmbeddedStatementsNode, Prism::InterpolatedStringNode
        node.compact_child_nodes.each { visit(_1,calls) }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map { Chain::EagerLimits.classify(*_1) }
  Chain::PaidLimits.report(data, Chain::EagerLimits.trials(data,groups), pairs.map(&:last))
end
