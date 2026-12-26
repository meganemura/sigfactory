# frozen_string_literal: true

# Lean holds what the conformance saw to the model of the text_questions
# contract. Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "text_questions"

class TextQuestionsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::TextQuestions::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    answers = Contracts::TextQuestions::SEEN.fetch("answers")
    assert_certificate(
      "an inquiry of another class" => { classes: ["ActiveSupport::StringInquirer", "String", "ActiveSupport::StringInquirer", "ActiveSupport::StringInquirer"] },
      "a question that every text answers" => { answers: answers.map { true } },
      "a text that does not answer its own question" => { answers: answers.map { false } }
    ) { |**changed| certified("text_questions", report: report(**changed), signatures: "") }
  end
end
