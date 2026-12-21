# frozen_string_literal: true

require_relative "super_fallback"
require_relative "../lean/selector_replay"

module GuardedSource
  module_function

  def argument(node)
    return if node.receiver
    params = node.parameters
    return unless params && params.compact_child_nodes.size == 1
    param = params.requireds.first
    param.name if param.is_a?(Prism::RequiredParameterNode)
  end

  def accepted?(node)
    name = argument(node)
    body = YieldSource.only(node.body)
    name && body.is_a?(Prism::OrNode) && YieldSource.read?(body.left, name) &&
      body.right.is_a?(Prism::ForwardingSuperNode) && !body.right.block
  end

  def reason(node)
    category = SuperFallback.reason(node)
    return unless category
    return :argument_fallback if accepted?(node)
    if category == :sequence_or_wrapped && node.body.is_a?(Prism::StatementsNode)
      last = node.body.body.last
      return :sequence_tail_super if last.is_a?(Prism::ForwardingSuperNode) && !last.block
    end
    category
  end

  def definition(text)
    return unless text.encoding == Encoding::UTF_8 && text.ascii_only?
    parsed = Prism.parse(text)
    return unless parsed.success?
    node = YieldSource.only(parsed.value.statements)
    node if node.is_a?(Prism::DefNode) && node.slice == text
  end

  def pair(child, before, after)
    node = definition(child)
    return unless node && accepted?(node)
    [before, after].map do |text|
      parent = definition(text)
      return unless parent && parent.name == node.name && argument(parent)
      literal = YieldSource.only(parent.body)
      return unless literal.is_a?(Prism::StringNode) && literal.slice.match?(/\A"[a-z]{0,32}"\z/)
      literal.unescaped.bytes.reduce(1) { |n, byte| n * 256 + byte }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { |root| puts JSON.generate(YieldScope.measure(root, classifier: GuardedSource, unit: :instance_super)) }
end
