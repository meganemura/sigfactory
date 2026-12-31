# frozen_string_literal: true

require_relative "compare_derived"

# Each inventory stands for the actual argument expressions at all
# callers of a single required slot. This does not discover callers.
types = %w[int str sym nil bool Float Regexp unknown array]
terms = types.map { { "tag" => "lit", "ty" => _1 } }
terms << { "tag" => "ivar_read", "name" => "@price" }
terms << { "tag" => "seq", "exprs" => terms.first(2) }
cases = (0..3).flat_map { |n| terms.repeated_permutation(n).to_a }
expected = CompareDerived.lean_answers(cases.map { { "argumentInventory" => _1 } })
actual = cases.map do |inventory|
  result = SigfactoryDerivedCore.chain_write_argument(inventory.map { Sigfactory::PlanReader.expr(_1) })
  next unless result.is_a?(SigfactoryDerivedCore::Some)

  text = result.value
  raise "invalid RBS" unless RBS::Parser.parse_type(text, require_eof: true).to_s == text
  text
end
raise "inventory mismatch" unless expected == actual
raise "empty inventory accepted" if actual.first
raise "no positive control" unless actual.include?("::Integer")
raise "mixed inventory accepted" if actual.fetch(cases.index(terms.first(2)))
puts JSON.generate(inventories: cases.size, accepted: actual.compact.size, mismatches: 0)
