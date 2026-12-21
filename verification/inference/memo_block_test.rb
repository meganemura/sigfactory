# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoBlockTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock"]
    code = +"import MemoBlock\nopen MemoBlock Truthiness\n"
    code << "def finish (x : Value) := MemoOptional.evaluate 1 x none (fun _ => some 2)\n"
    examples = VALUES.keys.product(STEPS.keys, STEPS.keys)
    examples.each do |old, a, b|
      actual = observe(old, [a, b])
      expected = actual == :raised ? "none" : "some (#{VALUES.fetch(actual)})"
      code << "example : run finish (#{VALUES.fetch(old)}) [#{STEPS.fetch(a)}, #{STEPS.fetch(b)}] = #{expected} := by decide\n"
    end
    assert_equal 245, examples.size
    Constructor.verify(code, models: models)
  end

  VALUES = { nil => ".nil", false => ".falseValue", cached: ".record 1 1",
             fresh: ".record 1 2", foreign: ".other 3" }.freeze
  STEPS = { next: ".advance", break: ".leave", return: ".escape .nil", raise: ".raised",
            reset: ".store .nil", corrupt: ".store (.other 3)", fill: ".store (.record 1 1)" }.freeze

  def observe(old, steps)
    @item = old
    steps.select do |step|
      case step
      when :next then next false
      when :break then break nil
      when :return then return nil
      when :raise then raise "stop"
      when :reset then @item = nil
      when :corrupt then @item = :foreign
      when :fill then @item = :cached
      end
    end
    @item ||= :fresh
  rescue RuntimeError
    :raised
  end
end
