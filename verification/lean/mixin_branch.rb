# frozen_string_literal: true

require_relative "mixin_ast"

module MixinBranch
  def self.extract(text, local)
    parsed = Prism.parse(text, scopes: [[local]])
    return unless parsed.success?
    nodes = parsed.value.statements.body
    index = nodes.index { _1.is_a?(Prism::IfNode) }
    return unless index
    branch = nodes.fetch(index)
    predicate = branch.predicate
    return unless predicate.is_a?(Prism::LocalVariableReadNode) && predicate.name == local
    other = branch.subsequent
    return if other && !other.is_a?(Prism::ElseNode)
    parts = [nodes.take(index), branch.statements&.body || [],
             other&.statements&.body || [], nodes.drop(index + 1)]
    lists = parts.map { |part| "[#{part.map { MixinAst.statement(_1) }.join(', ')}]" }
    "⟨#{lists.join(', ')}⟩"
  rescue ArgumentError
    nil
  end
end
