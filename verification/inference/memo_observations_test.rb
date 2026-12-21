# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoObservationsTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects", "MemoIdentity", "MemoMutation", "MemoObservations"]
    code = +"import MemoObservations\nopen MemoIdentity MemoObservations\n"
    code << "def old : Read := ⟨0, .record 1 0, .record 1 0⟩\n"
    code << "def current : Read := ⟨1, .record 1 0, .record 1 1⟩\n"
    actions = [:old, :current, [:old, 7], [:current, 0]]
    plans = actions.repeated_permutation(4).to_a
    plans.each do |plan|
      events = plan.each_with_index.map do |action, index|
        if action.is_a?(Array)
          ".store (#{action.first}, #{action.last})"
        else
          ".load #{index} #{action}"
        end
      end
      before = read(plan, false)
      after = read(plan, true)
      rows = before.filter_map do |index, n|
        "(#{index}, #{n}, #{after.fetch(index)})" if n != after.fetch(index)
      end
      code << "example : report (fun _ => 0) (fun _ => 0) [] [#{events.join(', ')}] = [#{rows.join(', ')}] := by decide\n"
    end
    assert_equal 256, plans.size
    Constructor.verify(code, models: models)
  end

  Item = Struct.new(:value)

  def read(plan, reset)
    old = Item.new(0)
    refs = { old: old, current: reset ? Item.new(0) : old }
    observations = {}
    plan.each_with_index do |action, index|
      if action.is_a?(Array)
        refs.fetch(action.first).value = action.last
      else
        observations[index] = refs.fetch(action).value
      end
    end
    observations
  end
end
