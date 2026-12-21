# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoEffectsTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects"]
    code = +"import MemoEffects\nopen MemoEffects Truthiness\n"
    cases = EFFECTS.keys.product(EFFECTS.keys, EFFECTS.keys)
    cases.each do |before, body, after|
      # Include zero trips, and an object that aliases the memo owner.
      valid = [0, 1, 2].product([true, false].repeated_permutation(3).to_a).all? do |count, aliases|
        Box.new.read(before, body, after, count, aliases) == :item
      end
      effect = "(.seq #{EFFECTS.fetch(before)} (.seq (.repeatAny #{EFFECTS.fetch(body)}) #{EFFECTS.fetch(after)}))"
      code << "example : transfer 1 true #{effect} = #{valid} := by decide\n"
    end
    assert_equal 125, cases.size
    Constructor.verify(code, models: models)
  end

  EFFECTS = { keep: ".keep", reset: "(.put .nil)", fill: "(.put (.record 1 0))",
              overwrite: "(.put (.other 0))", callback: ".unknown" }.freeze

  class Box
    def affect(action, target)
      case action
      when :reset then @item = nil
      when :fill then @item = :item
      when :overwrite then @item = :foreign
      when :callback then target.affect(:overwrite, nil)
      end
    end

    def read(before, body, after, count, aliases)
      targets = aliases.map { |same| same ? self : Box.new }
      affect(before, targets[0])
      count.times { affect(body, targets[1]) }
      affect(after, targets[2])
      @item ||= :item
    end
  end
end
