# frozen_string_literal: true

# The contract of String#inquiry: an ActiveSupport::StringInquirer, whose
# method_missing answers each question about the text, "draft".inquiry.draft?,
# by a comparison.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; text_questions_conformance.rb asks.

require_relative "../../../contract"

module Contracts
  class TextQuestions < Contract
    about "The inquiry of a text is an ActiveSupport::StringInquirer, and each question that no method of a String answers gives a bool."

    INQUIRER = "ActiveSupport::StringInquirer"
    MISSING = "#{INQUIRER}#method_missing"

    stands_on "activesupport",
      "lib/active_support/core_ext/string/inquiry.rb" => ["String#inquiry: ActiveSupport::StringInquirer.new(self)"],
      "lib/active_support/string_inquirer.rb" => ["ActiveSupport::StringInquirer#method_missing: self == method_name[0..-2]"]
    at_run_time "== of a String and [] of a Symbol", guarded: "the booted app says that Ruby answers both (core:), and the texts of the app are read on each run"
    at_run_time "the methods of a String on an inquirer", guarded: "the booted app says that no module stands between the inquirer's class and String, and that the class has no public method (the text_inquirer gate)"
    at_run_time "the questions a text is asked", guarded: "the gem declares the ones that the checked files ask of any value, but for a name that a class or module above the inquirer has"
    observed_by "text_questions_conformance"

    gives "String#inquiry", "() -> ::#{INQUIRER}", by: ["String#inquiry", MISSING], makes: INQUIRER, core: ["String#==", "Symbol#[]"], closed: true, library_value: true, expands: "text_inquirer"
    answers "#{INQUIRER}#%{accessor}", "(*untyped, **untyped) ?{ (untyped) -> untyped } -> bool", by: [MISSING, "String#inquiry"], answered_by: MISSING, expands: "text_questions",
      where_typed: "String#inquiry"

    # What the conformance must see: the class each text gave, and for each
    # text and question whether the answer was true. A name that a String
    # has, such as empty?, is not among them.
    TEXTS = ["", "draft", "a b", "draft?"].freeze
    QUESTIONS = %w[draft paid draft_paid].freeze
    SEEN = { "classes" => [INQUIRER] * TEXTS.size, "answers" => TEXTS.flat_map { |text| QUESTIONS.map { |question| text == question } } }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", lean.list(seen.fetch("classes").map { lean.string(_1) }), lean.list(seen.fetch("answers").map(&:to_s)),
        about: "Each text gave an inquirer, and each question gave true for the text it names alone."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def state: () -> ::#{INQUIRER}\nend\nmodule ActiveSupport\n  class StringInquirer < ::String\n    def draft?: () -> bool\n  end\nend\n")
      probe.accepts "desk.state.draft?", desk: "::Desk", as: "bool"
      probe.accepts "desk.state", desk: "::Desk", as: "::String"
      probe.refuses "desk.state.draft?", desk: "::Desk", as: "::String"
    end
  end
end
