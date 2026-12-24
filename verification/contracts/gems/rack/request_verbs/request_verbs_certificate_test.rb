# frozen_string_literal: true

# Lean holds the questions that gave true for each verb to the comparison
# with that verb, and the written returns to bool. Each change below takes
# one answer away, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_verbs"

class RequestVerbsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RequestVerbs
  SIGNATURES = "module Rack\n  class Request\n    module Helpers\n#{CONTRACT::QUESTIONS.map { "      def #{_1}: () -> bool\n" }.join}    end\n  end\nend\n"

  def certify(signatures = SIGNATURES, **changed)
    yes = CONTRACT::SEEN.fetch("yes").merge(changed.transform_keys(&:to_s)).compact
    certified("request_verbs", report: { "observations" => { "yes" => yes } }, signatures:)
  end

  def test_lean_holds_each_verb_to_its_question_and_each_change_is_refused
    assert_certificate(
      "a verb with no question" => { get: [] },
      "a verb with two questions" => { head: %w[get? head?] },
      "a verb that was not asked" => { trace: nil }
    ) { |**changed| certify(**changed) }
  end

  def test_a_written_signature_that_holds_nil_is_refused
    taken, printed = certify(SIGNATURES.sub("def get?: () -> bool", "def get?: () -> bool?"))
    refute taken
    assert_match Contracts::ContractCase::REFUSED, printed
  end
end
