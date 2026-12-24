# frozen_string_literal: true

# Makes an inquirer of each text of the contract and asks it each question,
# with no argument, and with arguments and a block, which it ignores.

require_relative "../../../conformance"
require_relative "text_questions"

Contracts::Conformance.run("text_questions", plan: :required) do |check|
  require "active_support/all"

  contract = Contracts::TextQuestions
  name = ->(value) { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(value)) }
  check.observing do
    classes = contract::TEXTS.map { name.(_1.inquiry) }
    answers = contract::TEXTS.flat_map { |text| contract::QUESTIONS.map { |question| text.inquiry.public_send(:"#{question}?") } }
    given = contract::TEXTS.flat_map { |text| contract::QUESTIONS.map { |question| text.inquiry.public_send(:"#{question}?", 1, a: 2) { 3 } } }
    check.holds("arguments and a block change no answer") { given == answers }
    check.holds("a safe text gives an inquirer too") { name.("draft".html_safe.inquiry) == contract::INQUIRER && "draft".html_safe.inquiry.draft?.equal?(true) }
    check.holds("a frozen inquirer answers") { "draft".inquiry.freeze.paid?.equal?(false) }
    check.holds("a name of a String is the String's") { "draft".inquiry.start_with?("d").equal?(true) }
    check.saw(classes:, answers:)
  end
end
