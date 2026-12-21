# frozen_string_literal: true

require "prism"

# Report shape evidence only. Effects of prefixes and element calls are open.
module SuperArray
  module_function

  def shape(method)
    params = method.parameters
    return unless params && params.compact_child_nodes.size == 1 && params.requireds.size == 1
    formal = params.requireds.first
    return unless formal.is_a?(Prism::RequiredParameterNode)
    return unless method.body.is_a?(Prism::StatementsNode) && method.body.body.size == 1
    branch = method.body.body.first
    return unless branch.is_a?(Prism::IfNode) && branch.subsequent.is_a?(Prism::ElseNode)
    [branch.statements, branch.subsequent.statements].map do |arm|
      return unless arm
      call = arm.body.last
      return unless call.is_a?(Prism::SuperNode) && !call.block && call.arguments&.arguments&.size == 1
      array = call.arguments.arguments.first
      return unless array.is_a?(Prism::ArrayNode) && array.opening_loc
      return if array.elements.any? { |item| item.is_a?(Prism::SplatNode) }
      tail = array.elements.last
      return unless tail.is_a?(Prism::LocalVariableReadNode) && tail.name == formal.name
      [array.elements.size, arm.body.size - 1]
    end
  end

  def scan(source)
    tree = Prism.parse(source)
    raise ArgumentError unless tree.success?
    queue = [tree.value]
    shapes = []
    until queue.empty?
      n = queue.pop
      queue.concat(n.compact_child_nodes)
      shapes << shape(n) if n.is_a?(Prism::DefNode)
    end
    shapes.compact
  end
end
