# frozen_string_literal: true

# Lean holds what each call gave to its model of enqueue. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "enqueued_jobs"

class EnqueuedJobsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ENDINGS = Contracts::EnqueuedJobs::ENDINGS

  def certify(endings: ENDINGS)
    certified("enqueued_jobs", report: { "observations" => { "endings" => endings } }, signatures: "")
  end

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a refused job given back" => { endings: ENDINGS.merge("refused" => "job") },
      "a taken job that gave what the adapter gave" => { endings: ENDINGS.merge("taken" => "Symbol") },
      "a held job that gave false" => { endings: ENDINGS.merge("held" => "false") }
    ) { |**changed| certify(**changed) }
  end
end
