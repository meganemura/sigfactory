# frozen_string_literal: true

require_relative "yield_source"

# The guard must resolve to Kernel#block_given? in this method's frame.
module YieldGuard
  extend self

  def extract(text)
    parsed = Prism.parse(text)
    return unless parsed.success?
    method = YieldSource.only(parsed.value.statements)
    return unless method.is_a?(Prism::DefNode) && !method.receiver
    slot = YieldSource.single(method.parameters) or return
    sequence(method.body, slot)
  rescue ArgumentError
    nil
  end

  def sequence(body, slot)
    return ".skip" unless body
    raise ArgumentError unless body.is_a?(Prism::StatementsNode)
    body.body.reverse_each.reduce(".skip") { |k, stmt| "(.seq #{lower(stmt, slot)} #{k})" }
  end

  def lower(stmt, slot)
    case stmt
    when Prism::NilNode then return ".skip"
    when Prism::ReturnNode then return ".stop" unless stmt.arguments
    when Prism::YieldNode
      args = stmt.arguments&.arguments
      return ".emit" if args&.one? && YieldSource.read?(args.first, slot)
    when Prism::IfNode, Prism::UnlessNode
      pred = stmt.predicate
      raise ArgumentError unless pred.is_a?(Prism::CallNode) && pred.name == :block_given? &&
                                 !pred.receiver && !pred.block && !pred.arguments
      inverted = stmt.is_a?(Prism::UnlessNode)
      other = inverted ? stmt.else_clause : stmt.subsequent
      raise ArgumentError if other && !other.is_a?(Prism::ElseNode)
      yes = sequence(stmt.statements, slot)
      no = sequence(other&.statements, slot)
      yes, no = no, yes if inverted
      return "(.branch #{yes} #{no})"
    end
    raise ArgumentError
  end
end
