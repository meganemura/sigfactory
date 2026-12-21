# frozen_string_literal: true

require_relative "constructor_parent"

# Count only calls used directly as the predicate. In particular, the
# operands of && and || are not counted as direct predicate roots.
module CallerDecisions
  def self.count(sources)
    nodes = ConstructorParent.walk(sources.map do |source|
      parsed = Prism.parse(source)
      raise "parse failed" unless parsed.success?
      parsed.value
    end)
    tests = nodes.select { |n| n.is_a?(Prism::IfNode) || n.is_a?(Prism::UnlessNode) }
    roots = tests.map(&:predicate).grep(Prism::CallNode)
    zero = roots.reject { |n| n.arguments || n.block || n.safe_navigation? }
    yield nodes, zero.reject(&:receiver) if block_given?
    {conditions: tests.size, call_roots: roots.size, no_args_block_or_safe_navigation: zero.size,
     implicit_receiver: zero.count { |n| !n.receiver }}
  end
end

ConstructorParent.run(ARGV) { CallerDecisions.count(_1) } if $PROGRAM_NAME == __FILE__
