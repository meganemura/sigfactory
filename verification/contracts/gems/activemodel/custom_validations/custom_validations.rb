# frozen_string_literal: true

# The contract of validate with the name of a method or with a block: each
# runs on the record, and only the errors that it adds decide whether the
# record is valid. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; custom_validations_conformance.rb runs the checks.

require_relative "../../../contract"

module Contracts
  class CustomValidations < Contract
    about "A method or a block given to validate runs with the record as self, its value is dropped, and the record is valid where no check that ran added an error; throw :abort ends the checks and adds none. It speaks of checks that are added once each, with no prepend, and that take no error away, whose first name is none of :before, :after, and :around, in a class with no callback around the validation."
    after "validations"

    stands_on "activemodel",
      "lib/active_model/validations.rb" => [
        "ActiveModel::Validations::ClassMethods#validate: set_callback(:validate, *args, options, &block)",
        "ActiveModel::Validations#valid?: errors.clear",
        "ActiveModel::Validations#valid?: run_validations!",
        "ActiveModel::Validations#run_validations!: _run_validate_callbacks",
        "ActiveModel::Validations#run_validations!: errors.empty?"
      ]
    at_run_time "the errors that a check adds", free: "the model takes it as a part of the check"
    at_run_time "the conditions of a check", free: "a check whose if:, unless:, or on: does not hold does not run"
    at_run_time "the before_validation and after_validation callbacks of the class", guarded: "the model speaks of a class with none; the conformance holds that one that aborts makes the record invalid with no error, and that valid? does not count an error that one adds after"
    observed_by "custom_validations_conformance"

    # What self was in each form; and for each case its checks in order
    # (whether each is asked, adds an error, throws :abort, and gives a true
    # value), whether the record was valid, and how many checks ran.
    SEEN = {
      results: {
        "self" => { "method" => "record", "block" => "record", "block with a parameter" => "record" },
        "valid" => {
          "no check" => [[], true, 0],
          "one that gives false" => [[[true, false, false, false]], true, 1],
          "one that gives true" => [[[true, false, false, true]], true, 1],
          "one that adds" => [[[true, true, false, true]], false, 1],
          "one that adds, then one that does not" => [[[true, true, false, true], [true, false, false, true]], false, 2],
          "one that is not asked" => [[[false, true, false, true]], true, 0],
          "abort, then one that adds" => [[[true, false, true, false], [true, true, false, true]], true, 1],
          "one that adds and aborts" => [[[true, true, true, false], [true, false, false, true]], false, 1]
        }
      }
    }.freeze
    FORMS = { "method" => "method", "block" => "block", "block with a parameter" => "blockWithParameter" }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      forms = FORMS.map { |form, name| lean.tuple(lean.tag(name), lean.tag(results.fetch("self").fetch(form) == "record" ? "record" : "other")) }
      lean.decide "runsOn", lean.list(forms), about: "Each form ran with the record as self."
      cases = results.fetch("valid").values.map do |checks, valid, ran|
        given = checks.map { |asked, adds, aborts, gives| "{ asked := #{asked}, adds := #{adds}, aborts := #{aborts}, gives := #{gives} }" }
        lean.tuple(lean.list(given), valid == true, Integer(ran))
      end
      lean.decide "agrees", lean.list(cases), about: "The record was valid where no check that ran added an error."
    end

    def self.examples(_probe, _report) = nil
  end
end
