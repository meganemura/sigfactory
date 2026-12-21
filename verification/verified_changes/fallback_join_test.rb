# frozen_string_literal: true

require "minitest/autorun"
require_relative "truthiness"

class FallbackJoinTest < Minitest::Test
  MODELS = VerifiedChanges::MethodInputs::MODELS + ["NilGuard", VerifiedChanges::Truthiness::FLOW,
                                                   "Truthiness", "FallbackJoin"]

  def test_normal_returns
    Constructor.verify(<<~LEAN, models: MODELS)
      import FallbackJoin
      open Truthiness
      example : ∃ id, orElse .nil (fun _ => .record 1 7) = .record 1 id :=
        sameModel 1 [] .nil _ rfl (fun _ => ⟨7, rfl⟩)
      example : ∃ id, orElse (.record 1 2) (fun _ => .nil) = .record 1 id :=
        sameModel 1 [2] _ _ rfl (by simp)
      example : ∃ s, orElse .nil (fun _ => .text "") = .text s :=
        textDefault _ _ (.inl rfl) ⟨"", rfl⟩
    LEAN
  end

  def test_wrong_model_on_miss
    error = assert_raises(RuntimeError) do
      Constructor.verify(<<~LEAN, models: MODELS)
        import FallbackJoin
        open Truthiness
        example : ∃ id, orElse .nil (fun _ => .record 2 7) = .record 1 id :=
          sameModel 1 [] .nil _ rfl (fun _ => ⟨7, rfl⟩)
      LEAN
    end
    assert_match(/mismatch|expected to have type/, error.message)
  end
end
