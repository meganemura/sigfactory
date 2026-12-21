# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoBranchesTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects", "MemoIdentity", "MemoMutation", "MemoObservations", "MemoBranches"]
    code = +"import MemoBranches\nopen MemoBranches MemoIdentity\n"
    code << "def old : Read := ⟨0, .record 1 0, .record 1 0⟩\n"
    code << "def current : Read := ⟨1, .record 1 0, .record 1 1⟩\n"
    guards = { truth: "(fun _ => true)", zero: "(fun n => n == 0)", even: "(fun n => n % 2 == 0)" }
    plans = (0..3).to_a.product((0..3).to_a, guards.keys, guards.keys)
    plans.each do |initial, n, g, h|
      left, right = [false, true].map { run_case(initial, n, g, h, _1) }
      split = left.zip(right).find { |a, b| a != b }
      expected = split ? "some (#{split[0][0]}, #{split[0][1]}, #{split[1][1]})" : "none"
      yes = "(.test 1 current #{guards.fetch(h)} .done .done)"
      no = "(.store (current, 0) (.test 2 old #{guards.fetch(h)} .done .done))"
      prog = "(.store (old, #{n}) (.test 0 current #{guards.fetch(g)} #{yes} #{no}))"
      code << "example : first (fun _ => #{initial}) (fun _ => #{initial}) #{prog} = #{expected} := by decide\n"
    end
    assert_equal 144, plans.size
    Constructor.verify(code, models: models)
  end

  Item = Struct.new(:value)

  def guard(kind, value)
    case kind
    when :truth then !!value
    when :zero then value.zero?
    when :even then value.even?
    end
  end

  def run_case(initial, n, g, h, reset)
    old = Item.new(initial)
    current = reset ? Item.new(initial) : old
    old.value = n
    if guard(g, current.value)
      [[0, true], [1, guard(h, current.value)]]
    else
      current.value = 0
      [[0, false], [2, guard(h, old.value)]]
    end
  end
end
