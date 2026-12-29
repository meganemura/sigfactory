# frozen_string_literal: true

require_relative "paired"

module FieldPaths
  module_function

  # Recognize an unconditional assignment on the left of the first guard.
  # Normal fallthrough implies truthiness only under ordinary negation.
  def gate(body, read)
    return unless body.body.is_a?(Prism::StatementsNode)
    statements = body.body.body
    branch = statements.first
    return unless branch.is_a?(Prism::IfNode) && !branch.subsequent
    return unless branch.statements&.body&.size == 1 && branch.statements.body.first.is_a?(Prism::ReturnNode)
    test = branch.predicate
    return unless test.is_a?(Prism::OrNode)
    neg = test.left
    return unless neg.is_a?(Prism::CallNode) && neg.name == :! && !neg.arguments && !neg.block && !neg.safe_navigation?
    paren = neg.receiver
    return unless paren.is_a?(Prism::ParenthesesNode) && paren.body.is_a?(Prism::StatementsNode)
    return unless paren.body.body.size == 1
    write = paren.body.body.first
    return unless write.is_a?(Prism::InstanceVariableWriteNode) && write.name == read.name
    later = statements.index { ResponseRoute.nodes(_1).include?(read) }
    return unless later&.positive?
    stores = ResponseRoute.nodes(body).select do |n|
      n.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) && n.name == read.name
    end
    return unless stores == [write]
    [write, later - 1]
  end

  def measure(source, totals)
    seen = Set.new
    Paired.inventory(source, totals) do |scanner, origin, expr, side, _closed|
      key = scanner.field(origin, expr.name)
      totals[[:side, side]] += 1
      if seen.add?(key)
        totals[:fields] += 1
        scanner.graph.rows.fetch(key, []).each do |row|
          totals[[:edge, row.stop || row.source&.slice(0) || :literal]] += 1
        end
      end
      bodies = scanner.defs.fetch(origin)
      guard = gate(bodies.first, expr) if bodies.one?
      next ShortCircuit::DOMAIN unless guard
      write, distance = guard
      totals[:guarded] += 1
      totals[:intervening_statements] += 1 if distance.positive?
      if write.value.is_a?(Prism::CallNode)
        dest = scanner.origin(write.value, origin)
        totals[[:visible_rhs, scanner.defs.key?(dest)]] += 1
      end
      ShortCircuit::DOMAIN - ShortCircuit::FALSEY
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  totals = Hash.new(0)
  ARGV.each { |root| FieldPaths.measure(Input.read(root), totals) }
  p totals
end
