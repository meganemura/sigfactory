# frozen_string_literal: true

require_relative "formal_exits"

module Chain
  class PriorExits < FormalExits
    ROOT_KIND = :prior

    def self.route(node,value)
      return unless local_kind(node,value) == :prior
      return :send if value.is_a?(Prism::CallNode)
      rhs = node.body.body.find { |part| part.is_a?(Prism::LocalVariableWriteNode) && part.name == value.name }.value
      case rhs
      when Prism::CallNode then :call_result
      when Prism::ArrayNode, Prism::HashNode then :container
      else :other
      end
    end

  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::PriorExits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::PriorExits.trials(data,groups), pairs.map(&:last))
end
