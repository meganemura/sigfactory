# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoMutationTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects", "MemoIdentity", "MemoMutation"]
    code = +"import MemoMutation\nopen MemoIdentity MemoMutation\n"
    choices = [0, 1, 2].product([0, 7])
    plans = [true, false].repeated_permutation(2).to_a
    plans.each_with_index do |plan, k|
      objects = history(plan)
      objects.each_with_index do |obj, i|
        code << "def r#{k}_#{i} : Read := ⟨#{i}, .record 1 0, .record 1 #{obj.object_id}⟩\n"
      end
      choices.product(choices).each do |writes|
        terms = writes.map { |i, n| "(r#{k}_#{i}, #{n})" }.join(", ")
        before = replay(history([false, false]), writes)
        after = replay(history(plan), writes)
        code << "example : (observed Read.before 0 r#{k}_2 [#{terms}], observed Read.afterEdit 0 r#{k}_2 [#{terms}]) = (#{before}, #{after}) := by decide\n"
      end
    end
    assert_equal 144, code.scan(/^example/).size
    Constructor.verify(code, models: models)
  end

  Item = Struct.new(:value)

  def history(plan)
    item = Item.new(0)
    [item] + plan.map do |reset|
      item = nil if reset
      item ||= Item.new(0)
    end
  end

  def replay(items, writes)
    writes.each { |i, n| items[i].value = n }
    items.last.value
  end
end
