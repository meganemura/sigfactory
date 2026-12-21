# frozen_string_literal: true

require_relative "caller_decisions"
require_relative "constructor_dispatch"

module PredicateBodies
  def self.count(sources)
    counts = nil
    CallerDecisions.count(sources) do |nodes, sites|
      parents = {}.compare_by_identity
      nodes.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      owners = {}.compare_by_identity
      nodes.each do |n|
        next unless n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode)
        index = ConstructorDispatch.index(n)
        index.values.flatten.each { |method| owners[method] = [index, n] }
      end
      counts = sites.map do |site|
        node = parents[site]
        node = parents[node] while node && !%i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(node.type)
        next :block if node && %i[block_node lambda_node].include?(node.type)
        index, owner = owners[node]
        next :outside_instance_def unless index
        defs = index.fetch(site.name, [])
        next :no_local_def if defs.empty?
        next :ambiguous unless defs.one?
        method = defs.first
        next :parameters if method.parameters
        body = method.body
        next :complex unless body.is_a?(Prism::StatementsNode) && body.body.one?
        expr = body.body.first
        yield expr, index, owner if block_given?
        case expr
        when Prism::CallNode then :call
        when Prism::InstanceVariableReadNode then :field
        when Prism::OrNode
          expr.left.is_a?(Prism::InstanceVariableReadNode) && expr.right.is_a?(Prism::ForwardingSuperNode) && !expr.right.block ? :fallback : :other_or
        else expr.type
        end
      end.tally
    end
    counts
  end
end

ConstructorParent.run(ARGV) { PredicateBodies.count(_1) } if $PROGRAM_NAME == __FILE__
