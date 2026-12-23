# frozen_string_literal: true

# Lean holds which calls came back in the conformance to the model, whose
# writer takes an object of the class, nil, and false alone. Each change
# below turns one answer round, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "association_writers"

class AssociationWritersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::AssociationWriters

  def certify(**changed)
    certified("association_writers", report: { "observations" => CONTRACT::SEEN.merge(changed.transform_keys(&:to_s)) }, signatures: "")
  end

  def test_lean_holds_the_calls_to_the_model_and_each_change_is_refused
    assert_certificate(
      "a record of another class that was taken" => { "create! other": true },
      "true that was taken" => { "writer yes": true },
      "an object that hands its calls on that was taken" => { "new wrapped": true },
      "nil that was refused" => { "update empty": false },
      "nil that was refused" => { "assign_attributes empty": false }
    ) { |**changed| certify(**changed) }
  end

  def test_a_call_the_conformance_did_not_make_stops_the_certificate
    assert_raises(KeyError) do
      certified("association_writers", report: { "observations" => CONTRACT::SEEN.except("writer target") }, signatures: "")
    end
  end
end
