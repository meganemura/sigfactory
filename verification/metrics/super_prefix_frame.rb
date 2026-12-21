# frozen_string_literal: true

require_relative "guarded_source"

module SuperPrefixFrame
  module_function

  def reason(node)
    return unless GuardedSource.reason(node) == :sequence_tail_super

    prefix = node.body.body[0...-1]
    write = prefix.first
    if prefix.one? && GuardedSource.argument(node) &&
       write.is_a?(Prism::InstanceVariableWriteNode) && write.value.is_a?(Prism::StringNode)
      return :literal_store
    end

    return :indexed_update if prefix.any? { |n| n.is_a?(Prism::IndexOrWriteNode) }
    return :branch if prefix.any? { |n| n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode) }

    :other
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { |root| puts JSON.generate(YieldScope.measure(root, classifier: SuperPrefixFrame, unit: :tails)) }
end
