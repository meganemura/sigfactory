# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoIdentityTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects", "MemoIdentity"]
    code = +"import MemoIdentity\nopen MemoIdentity\n"
    plans = [true, false].repeated_permutation(3).to_a
    plans.product(plans).each do |before, after|
      a, b = [before, after].map { history(_1) }
      pairs = (0...a.size).to_a.combination(2).filter_map do |i, j|
        "(#{i}, #{j})" if a[i].equal?(a[j]) != b[i].equal?(b[j])
      end
      reads = a.each_index.map do |i|
        "⟨#{i}, .record 1 #{a[i].object_id}, .record 1 #{b[i].object_id}⟩"
      end
      code << "example : diff [#{reads.join(', ')}] = [#{pairs.join(', ')}] := by decide\n"
    end
    Constructor.verify(code, models: models)
  end

  Item = Data.define(:value)

  def history(plan)
    item = Item.new(1)
    items = [item] + plan.map do |reset|
      item = nil if reset
      item ||= Item.new(1)
    end
    assert_equal 1, items.uniq.size
    items
  end
end
