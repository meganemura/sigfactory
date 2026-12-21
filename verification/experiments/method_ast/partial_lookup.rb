# frozen_string_literal: true

require_relative "source_lookup"
require_relative "constructor"

# Index individual occurrences, since a module can occur more than once.
# Missing evidence is never projected as a known miss.
module PartialLookup
  def self.check(result, observed:)
    slots = result.slots
    ids = {}
    terms = slots.map.with_index do |slot, i|
      next "none" unless observed.include?(i)
      case slot.kind
      when :body
        id = ids[[slot.owner, slot.definition]] ||= ids.size
        "some (.body #{id})"
      when :blocked then "some .blocked"
      when :miss then "some .miss"
      else raise ArgumentError, "unknown slot"
      end
    end
    stop = slots.each_index.find { |i| !observed.include?(i) || slots[i].kind != :miss }
    selected = slots[stop] if stop && observed.include?(stop) && slots[stop].kind == :body
    expected = selected ? "some #{ids.fetch([selected.owner, selected.definition])}" : "none"
    Constructor.verify(<<~LEAN, models: %w[Lookup PartialLookup])
      import PartialLookup
      open PartialLookup
      def chain : List (Option Lookup.Slot) := [#{terms.join(', ')}]
      example : winner chain = #{expected} := by decide
      theorem replay (id : Nat) : winner chain = some id ↔
          ∀ ys, Fits chain ys → Lookup.resolve ys = some id := exactWinner chain id
    LEAN
    selected
  end
end
