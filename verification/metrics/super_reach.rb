# frozen_string_literal: true

require_relative "super_prefix_frame"

module SuperReach
  module_function

  def predicate?(expr)
    expr.is_a?(Prism::CallNode) && !expr.block && !expr.safe_navigation?
  end

  def reason(node)
    return unless SuperPrefixFrame.reason(node) == :branch

    prefix = node.body.body[0...-1]
    guard = prefix.first
    if prefix.one? && guard.is_a?(Prism::IfNode) && !guard.subsequent
      test = guard.predicate
      action = YieldSource.only(guard.statements)
      if test.is_a?(Prism::OrNode) && predicate?(test.left) && predicate?(test.right) &&
         action.is_a?(Prism::ReturnNode) && action.arguments&.arguments&.one? &&
         action.arguments.arguments.first.is_a?(Prism::FalseNode)
        return :return_false_or
      end
    end
    if prefix.one? && guard.is_a?(Prism::UnlessNode) && !guard.else_clause && predicate?(guard.predicate)
      action = YieldSource.only(guard.statements)
      return :raise_send if predicate?(action) && !action.receiver && action.name == :raise
    end

    params = node.parameters&.compact_child_nodes&.filter_map { |p| p.name if p.respond_to?(:name) } || []
    rebind = prefix.any? do |expr|
      expr.breadth_first_search do |part|
        part.is_a?(Prism::LocalVariableWriteNode) && part.depth.zero? && params.include?(part.name)
      end
    end
    rebind ? :formal_write : :other_effect
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { |root| puts JSON.generate(YieldScope.measure(root, classifier: SuperReach, unit: :branches)) }
end
