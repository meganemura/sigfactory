# frozen_string_literal: true

require "minitest/autorun"
require_relative "reader_contracts"

class ReaderContractsTest < Minitest::Test
  def test_schema_projection
    columns = [{ kind: :string, required: true }, { kind: :string, required: false },
               { kind: :bigint, required: false }, { kind: :datetime, required: true },
               { kind: :datetime, required: false }, { kind: :boolean, required: true },
               { kind: :boolean, required: false }, { kind: :array, required: true }]
    assert_equal({ "String" => 1, "String?" => 1, "Integer?" => 1, "bool" => 1, "bool?" => 1,
                   "Time | ActiveSupport::TimeWithZone" => 1, "(Time | ActiveSupport::TimeWithZone)?" => 1,
                   unsupported_kind: 1 },
                 VerifiedChanges::ReaderContracts.templates(columns))
  end

  def test_unloaded_and_overridden_results
    Constructor.verify(<<~LEAN, models: VerifiedChanges::ReaderContracts::MODELS)
      import GeneratedReader
      open GeneratedReader PartialLookup
      def required : Columns.Decl := ⟨.string, some false⟩
      theorem noNil (v : MethodInput.Values) : ¬ v.has (output required) v.nilRef := by
        simp [MethodInput.Values.has, (v.nilTag v.nilRef).mpr rfl,
          MethodInput.Kind.allows, output, required]
      example (v : MethodInput.Values) :
          ¬ v.has (output required) (invoke v [.body 1] 1 .unsaved v.nilRef) := noNil v
      example (v : MethodInput.Values) :
          ¬ v.has (output required) (invoke v [.body 1] 1 .dirty v.nilRef) := noNil v
      example (v : MethodInput.Values) :
          ¬ v.has (output required) (invoke v [.body 2, .body 1] 1 (.loaded (.varchar "x")) v.nilRef) :=
        noNil v
      example : winner [none, some (.body 1)] = none := by decide
      def witnessed := checked 1 required [some .miss, some (.body 1)] (by decide)
    LEAN
  end
end
