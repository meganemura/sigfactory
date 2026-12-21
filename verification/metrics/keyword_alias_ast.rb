# frozen_string_literal: true

require "prism"

module KeywordAliasAst
  module_function

  def local?(node)
    node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero?
  end

  def lower(method, callee, key)
    return unless method.is_a?(Prism::DefNode) && !method.receiver
    return unless method.body.is_a?(Prism::StatementsNode) && method.parameters&.compact_child_nodes&.one?

    arg = method.parameters.requireds.first
    return unless arg.is_a?(Prism::RequiredParameterNode)

    ids = Hash.new { |table, name| table[name] = table.size }
    first = ids[arg.name]
    *body, send = method.body.body
    return unless send.is_a?(Prism::CallNode) && send.name == callee && !send.receiver && !send.block
    return unless send.arguments&.arguments&.one? && local?(send.arguments.arguments.first)

    last = ids[send.arguments.arguments.first.name]
    terms = body.map do |stmt|
      case stmt
      when Prism::LocalVariableWriteNode
        return unless stmt.depth.zero? && local?(stmt.value)

        ".copy #{ids[stmt.name]} #{ids[stmt.value.name]}"
      when Prism::CallNode
        return unless local?(stmt.receiver) && !stmt.block && !stmt.safe_navigation?

        receiver = ids[stmt.receiver.name]
        args = stmt.arguments&.arguments || []
        if stmt.name == :clear && args.empty?
          ".clear #{receiver}"
        elsif stmt.name == :delete && args.one? && args.first.is_a?(Prism::SymbolNode) &&
              args.first.slice.match?(/\A:[a-zA-Z_]\w*\z/)
          ".delete #{receiver} #{args.first.unescaped == key.to_s ? 1 : 2}"
        else
          return
        end
      else
        return
      end
    end
    "Sigfactory.KeywordAliasAst.lower 1 #{last} [#{first}] [] [#{terms.join(', ')}]"
  end
end
