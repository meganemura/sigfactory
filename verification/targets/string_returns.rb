# frozen_string_literal: true

require "prism"
require "json"

module StringReturns
  module_function

  # Allow only parameterless reads. An arbitrary interpolation could
  # return from the enclosing method or invoke the supplied block.
  def read?(node)
    return true if node.is_a?(Prism::InstanceVariableReadNode) || node.is_a?(Prism::SelfNode)

    node.is_a?(Prism::CallNode) && !node.arguments && !node.block &&
      (node.receiver.nil? || read?(node.receiver))
  end

  def extract(expr)
    context = :bare
    if expr.is_a?(Prism::InstanceVariableWriteNode)
      context = :ivar
      expr = expr.value
    elsif expr.is_a?(Prism::CallNode) && expr.attribute_write?
      return unless expr.equal_loc && !expr.safe_navigation? && !expr.block && read?(expr.receiver)
      return unless expr.arguments&.arguments&.one?

      context = :writer
      expr = expr.arguments.arguments.first
    end
    parts = case expr
            when Prism::StringNode then [expr]
            when Prism::InterpolatedStringNode then expr.parts
            else return
            end
    chunks = parts.map.with_index do |part, index|
      case part
      when Prism::StringNode
        return unless part.unescaped.match?(%r{\A[a-zA-Z0-9_ ./:-]*\z})

        ".literal #{part.unescaped.to_json}"
      when Prism::EmbeddedStatementsNode
        body = part.statements&.body
        return unless body&.one? && read?(body.first)

        ".splice #{index}"
      else return
      end
    end
    { context: context, chunks: chunks }
  end
end
