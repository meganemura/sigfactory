# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoRejoinTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoBlock", "MemoEffects", "MemoIdentity", "MemoMutation", "MemoObservations", "MemoBranches", "MemoRejoin"]
    code = +<<~LEAN
      import MemoRejoin
      open MemoRejoin MemoIdentity
      def old : Read := ⟨0, .record 1 0, .record 1 0⟩
      def current : Read := ⟨1, .record 1 0, .record 1 1⟩
      def testJoin (refs : List Read) (t f : Nat) :=
        let prog := MemoBranches.Program.store (old, 7)
          (.test 0 current (fun n => n == 0) (.store (current,t) .done) (.store (current,f) .done))
        check refs (finish Read.before (fun _ => 0) prog) (finish Read.afterEdit (fun _ => 0) prog)
    LEAN
    plans = [0, 1, 7].product([0, 1, 7], [%w[old], %w[current], %w[old current]])
    totals = plans.map do |t, f, refs|
      probes = [nil, *refs].product(refs)
      same = probes.all? do |write, read|
        observe(false, t, f, write, read) == observe(true, t, f, write, read)
      end
      code << "example : testJoin [#{refs.join(', ')}] #{t} #{f} = #{same} := by decide\n"
      same
    end
    assert_equal 6, totals.count(true)
    Constructor.verify(code, models: models)
  end

  Item = Struct.new(:value)

  def observe(reset, t, f, write, read)
    old = Item.new(0)
    current = reset ? Item.new(0) : old
    old.value = 7
    current.value = current.value.zero? ? t : f
    refs = { "old" => old, "current" => current }
    refs.fetch(write).value = 8 if write
    refs.fetch(read).value
  end
end
