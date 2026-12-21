# frozen_string_literal: true

require_relative "yield_scope"

module SuperFallback
  def self.reason(method)
    return if method.receiver
    pending = method.compact_child_nodes
    found = false
    until pending.empty?
      node = pending.pop
      next if %i[def_node class_node module_node singleton_class_node].include?(node.type)
      found = true if %i[super_node forwarding_super_node].include?(node.type)
      pending.concat(node.compact_child_nodes)
    end
    return unless found
    body = YieldSource.only(method.body)
    return :sequence_or_wrapped unless body
    return :direct if %i[super_node forwarding_super_node].include?(body.type)
    return :call if body.type == :call_node
    return :branch if %i[if_node unless_node case_node].include?(body.type)
    return :other unless body.is_a?(Prism::OrNode)
    return :other_rhs unless %i[super_node forwarding_super_node].include?(body.right.type)
    return :other_lhs unless body.left.is_a?(Prism::InstanceVariableReadNode)
    return :parameters if method.parameters
    return :explicit_arguments if body.right.is_a?(Prism::SuperNode) && body.right.arguments
    return :block if body.right.block
    :candidate
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { puts JSON.generate(YieldScope.measure(_1, classifier: SuperFallback, unit: :instance_super)) }
end
