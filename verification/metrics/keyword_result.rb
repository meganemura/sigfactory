# frozen_string_literal: true

require_relative "keyword_alias_ast"

module KeywordResult
  module_function

  def expression(method)
    body = method.body
    body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
  end

  def link(klass, caller_name)
    return unless klass.is_a?(Prism::ClassNode) && klass.body.is_a?(Prism::StatementsNode)

    defs = {}
    klass.body.body.each do |node|
      next if node.is_a?(Prism::CallNode) && node.slice == "private"
      return unless node.is_a?(Prism::DefNode) && !node.receiver && !defs.key?(node.name)

      defs[node.name] = node
    end
    caller = defs[caller_name]
    return unless caller && !caller.parameters

    call = expression(caller)
    return unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block && call.arguments&.arguments&.one?

    packet = call.arguments.arguments.first
    return unless packet.is_a?(Prism::KeywordHashNode) && packet.elements.one?

    pair = packet.elements.first
    return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) &&
                  pair.key.slice.match?(/\A[a-z_]\w*:\z/) && pair.value.is_a?(Prism::StringNode)

    label = pair.key.unescaped
    middle = defs[call.name]
    return unless middle&.body.is_a?(Prism::StatementsNode)

    send = middle.body.body.last
    return unless send.is_a?(Prism::CallNode)

    reader = defs[send.name]
    return unless reader && reader.parameters&.compact_child_nodes&.one?

    param = reader.parameters.requireds.first
    read = expression(reader)
    return unless param.is_a?(Prism::RequiredParameterNode) && read.is_a?(Prism::CallNode) &&
                  read.name == :[] && !read.block && !read.safe_navigation? &&
                  KeywordAliasAst.local?(read.receiver) && read.receiver.name == param.name &&
                  read.arguments&.arguments&.one?

    key = read.arguments.arguments.first
    return unless key.is_a?(Prism::SymbolNode) && key.slice == ":#{label}"

    effects = KeywordAliasAst.lower(middle, reader.name, label)
    [label.to_sym, middle.name, reader.name, effects] if effects
  end
end
