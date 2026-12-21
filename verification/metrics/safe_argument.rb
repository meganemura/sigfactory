# frozen_string_literal: true

require_relative "constructor_parent"

module SafeArgument
  def self.count(sources)
    roots = sources.map do |source|
      parsed = Prism.parse(source)
      raise "invalid source" unless parsed.success?
      parsed.value
    end
    nodes = ConstructorParent.walk(roots)
    writes = {}.compare_by_identity
    nodes.grep(Prism::InstanceVariableWriteNode).each { |node| writes[node.value] = true }
    parents = {}.compare_by_identity
    nodes.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
    calls = nodes.grep(Prism::CallNode).select(&:safe_navigation?)
    ordinary = calls.reject { |node| node.block || node.attribute_write? }
    with_args = ordinary.select { |node| node.arguments }
    chains = calls.select { |node| parents[node].is_a?(Prism::CallNode) && parents[node].receiver.equal?(node) }
    ordinary_next = chains.reject { |node| parents[node].safe_navigation? }
    yield ordinary_next.map { |node| parents[node] }, parents if block_given?
    {safe_calls: calls.size, no_block_or_setter: ordinary.size,
     guarded_next: chains.count { |node| parents[node].safe_navigation? },
     ordinary_next: ordinary_next.size,
     ordinary_nil_name: ordinary_next.count { |node| nil.respond_to?(parents[node].name) },
     comparisons: ordinary_next.count { |node| parents[node].name == :== },
     with_args: with_args.size, direct_call_arg: with_args.count { |node| node.arguments.arguments.any?(Prism::CallNode) },
     field_rhs: ordinary.count { |node| writes[node] }, field_rhs_args: with_args.count { |node| writes[node] }}
  end
end

ConstructorParent.run(ARGV) { SafeArgument.count(_1) } if $PROGRAM_NAME == __FILE__
