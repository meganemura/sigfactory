# frozen_string_literal: true

require_relative "../targets/declaration_coverage"

# Compare the same source inventory with signatures from two fresh runs.
# Use TypeBreakdown's positions, including the shapes decided by a delegate.
class SlotOrigins < Sigfactory::TypeBreakdown
  def compare(rules:, generated:, hand:)
    before, known = inventory(rules)
    after, present = inventory(generated + hand)
    _, direct = inventory(hand)
    gained = present - known
    { total: after.size, rules: (present & known).size, direct: (gained & direct).size,
      indirect: (gained - direct).size, untyped: (after - present).size,
      overlap: (known & present & direct).size, lost: ((known & after) - present).size,
      only_before: (before - after).size, only_after: (after - before).size }
  end

  private

  def inventory(signatures)
    @places = @variables.map { |owner, name| [owner, ["ivar", name.to_s]] }.to_set
    missing = Set.new
    counts = measure(signatures) { |key, slot| missing << [key, slot] }.fetch(:total)
    raise ArgumentError, "missing or invalid signatures" unless counts

    present = @places - missing
    unless missing.subset?(@places) && counts[:total] == @places.size && counts[:typed] + counts[:interface] == present.size
      raise "slot identities disagree with the declaration counts"
    end

    [@places, present]
  end

  def slots(key, shapes, mappings, functions)
    super.tap do |positions|
      @places << [key, nil]
      positions.each { |slot| @places << [key, slot] }
    end
  end
end
