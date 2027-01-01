# frozen_string_literal: true

# The contract of valid? and invalid? on an object with Active Model's
# validations and on a record: valid? gives true, false, or nil where an
# around callback never yields, and invalid? gives true or false.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; validity_conformance.rb asks the
# objects.

require_relative "../../../contract"

module Contracts
  class Validity < Contract
    about "valid? gives true or false, and nil where an around callback of the validation never yields, on an object with Active Model's validations and on a record; invalid? gives true or false."

    MODEL = "ActiveModel::Validations"
    CALLBACKS = "ActiveModel::Validations::Callbacks"
    RECORD = "ActiveRecord::Validations"
    RUN = "ActiveSupport::Callbacks#run_callbacks"
    stands_on "activemodel",
      "lib/active_model/validations.rb" => [
        "ActiveModel::Validations#valid?: run_validations!",
        "ActiveModel::Validations#invalid?: !valid?(context)",
        "ActiveModel::Validations#run_validations!: errors.empty?",
        "ActiveModel::Validations#errors: @errors ||= Errors.new(self)"
      ],
      "lib/active_model/validations/callbacks.rb" => ["ActiveModel::Validations::Callbacks#run_validations!: _run_validation_callbacks { super }"]
    stands_on "activerecord", "lib/active_record/validations.rb" => ["ActiveRecord::Validations#valid?: errors.empty? && output"]
    stands_on "activesupport", "lib/active_support/callbacks.rb" => [
      "ActiveSupport::Callbacks#run_callbacks: env = Filters::Environment.new(self, false, nil)",
      "ActiveSupport::Callbacks#run_callbacks: env.value = !env.halted && (!block_given? || yield)"
    ]
    at_run_time "the validations and the callbacks of the class", free: "a before callback that throws :abort gives false and an around callback that never yields gives nil, which the type of valid? holds"
    at_run_time "the context", free: "it chooses the validations that run"
    observed_by "validity_conformance"
    assumes "ActiveModel::Errors#empty? is the one that Active Model hands to its Array, and no gem answers run_callbacks or _run_validation_callbacks on a model with a body of its own", "no value that a valid? gives answers ! with anything but true or false"

    VALID = "(?untyped context) -> bool?"
    INVALID = "(?untyped context) -> bool"
    RUNS = ["#{MODEL}#run_validations!", "#{CALLBACKS}#run_validations!"].freeze
    # Active Support makes the method of a kind of callback anew on each
    # class with one, so no owner is its own.
    KEPT = %w[_run_validation_callbacks run_callbacks].freeze
    ERRORS = "#{MODEL}#errors"
    gives "#{MODEL}#valid?", VALID, by: ["#{MODEL}#valid?", *RUNS, ERRORS, RUN], calls: [*RUNS, ERRORS], kept_names: KEPT
    # Ruby's ! gives true or false for whatever valid? gives, so a valid? of
    # another class, as the one of a record, takes nothing away.
    gives "#{MODEL}#invalid?", INVALID, by: ["#{MODEL}#invalid?"]
    gives "#{RECORD}#valid?", VALID, by: ["#{RECORD}#valid?", "#{MODEL}#valid?", *RUNS, ERRORS, RUN], calls: [*RUNS, ERRORS], kept_names: KEPT

    # What valid? gave on each kind of object, and what invalid? gave.
    SEEN = {
      "object" => { "no error" => [true, false], "an error" => [false, true] },
      "object with callbacks" => { "no error" => [true, false], "an error" => [false, true], "a halt" => [false, true], "no yield" => [nil, true] },
      "record" => { "no error" => [true, false], "an error" => [false, true], "a halt" => [false, true], "no yield" => [nil, true], "an error after" => [false, true] }
    }.freeze
    # What the callbacks did: how they went, whether a check left an error,
    # and whether a callback added one after.
    RAN = { "no error" => [:yielded, false, false], "an error" => [:yielded, true, false], "a halt" => [:halted, false, false], "no yield" => [:kept, false, false], "an error after" => [:yielded, false, true] }.freeze

    ANSWERS = { true => "yes", false => "no", nil => "nothing" }.freeze

    def self.write(page)
      page.observed(given: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      given = report.fetch("observations").fetch("given")
      rows = SEEN.flat_map do |kind, calls|
        calls.keys.map do |call|
          way, failed, after = RAN.fetch(call)
          lean.tuple(kind == "record", lean.tag(way), failed, after, *given.fetch(kind).fetch(call).map { lean.tag(ANSWERS.fetch(_1)) })
        end
      end
      lean.decide "agrees", lean.list(rows), about: "valid? and invalid? gave the answers of the model."
    end

    def self.examples(_probe, _report) = nil
  end
end
