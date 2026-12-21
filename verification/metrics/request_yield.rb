# frozen_string_literal: true

require_relative "yield_scope"

# Syntax candidates only. No receiver, block presence or effect evidence.
module RequestYield
  def self.nodes(root)
    list = [root]
    list.each { list.concat(_1.compact_child_nodes) }
    list
  end

  def self.reason(method)
    tree = nodes(method)
    yields = tree.grep(Prism::YieldNode)
    return if yields.empty?
    calls = tree.grep(Prism::CallNode).select do |call|
      call.name == :request && call.block.is_a?(Prism::BlockNode) &&
        nodes(call.block).any? { _1.is_a?(Prism::YieldNode) }
    end
    return if calls.empty?
    return :multiple unless calls.one? && yields.one?
    return :scope if tree.drop(1).any? { %i[def_node class_node module_node singleton_class_node lambda_node forwarding_parameter_node forwarding_arguments_node].include?(_1.type) }
    call = calls.first
    block = call.block
    params = block.parameters
    return :binding unless params.is_a?(Prism::BlockParametersNode) && params.locals.empty?
    name = YieldSource.single(params.parameters)
    return :binding unless name && !call.safe_navigation? && call.receiver
    stmt = YieldSource.only(block.body)
    return :branch unless stmt.is_a?(Prism::IfNode) && stmt.subsequent.is_a?(Prism::ElseNode)
    pred = stmt.predicate
    return :predicate unless pred.is_a?(Prism::CallNode) && pred.name == :is_a? && !pred.block &&
      !pred.safe_navigation? && YieldSource.read?(pred.receiver, name) && pred.arguments&.arguments&.size == 1
    path = pred.arguments.arguments.first
    path = path.parent while path.is_a?(Prism::ConstantPathNode)
    return :predicate unless path.nil? || path.is_a?(Prism::ConstantReadNode)
    return :retry if stmt.statements && nodes(stmt.statements).any? { %i[redo_node retry_node].include?(_1.type) }
    site = YieldSource.only(stmt.subsequent.statements)
    return :site unless site.is_a?(Prism::YieldNode) && site.arguments&.arguments&.size == 1
    return :value unless YieldSource.read?(site.arguments.arguments.first, name)
    :conditional_input
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { puts JSON.generate(YieldScope.measure(_1, classifier: RequestYield, unit: :request_wrappers)) }
end
