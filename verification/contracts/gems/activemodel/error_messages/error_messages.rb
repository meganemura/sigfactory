# frozen_string_literal: true

# The contract of a model's error messages: full_messages gives an Array.
# What the Array holds stays untyped, since a message may be any object
# that code passes. README.md beside this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type. It loads no gem; error_messages_conformance.rb loads Active Model.

require_relative "../../../contract"

module Contracts
  class ErrorMessages < Contract
    about "ActiveModel::Errors#full_messages gives an Array, one message for each error."
    after "model_errors"

    stands_on "activemodel", "lib/active_model/errors.rb" => [
      "ActiveModel::Errors#initialize: @errors = []",
      "ActiveModel::Errors#initialize_dup: @errors = other.errors.deep_dup",
      "ActiveModel::Errors#copy!: @errors = other.errors.deep_dup",
      "ActiveModel::Errors#full_messages: @errors.map(&:full_message)"
    ]
    stands_on "activesupport", "lib/active_support/core_ext/object/deep_dup.rb" => ["Array#deep_dup: map(&:deep_dup)"]
    at_run_time "@errors", guarded: "initialize puts an Array there, and a dup the copy of one. copy! takes any object, so a call of it in the app takes the type away, " \
      "and so does a write of the variable"
    at_run_time "map of that Array", guarded: "the booted app says that Ruby answers it (core:), and the texts of the app are read on each run"
    observed_by "error_messages_conformance"

    MESSAGES = "() -> ::Array[untyped]"
    # The copies read the list of the other object through its reader,
    # which that object may answer itself.
    gives "ActiveModel::Errors#full_messages", MESSAGES, keeps: "@errors", writers: ["copy!"], calls: ["ActiveModel::Errors#errors", "Array#deep_dup"], core: ["Array#map"], closed: true,
      by: ["ActiveModel::Errors#full_messages", "ActiveModel::Errors#initialize", "ActiveModel::Errors#initialize_dup", "ActiveModel::Errors#copy!", "Array#deep_dup"]

    # What the conformance must see: the classes of the list with no error,
    # with two, and on a dup, the class of each message, one of them passed
    # as a number, and what copy! of another object gives.
    SEEN = { "lists" => %w[Array Array Array], "messages" => %w[String Integer], "copied" => "Integer" }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", lean.list(seen.fetch("lists").map { lean.string(_1) }), lean.list(seen.fetch("messages").map { lean.string(_1) }), lean.string(seen.fetch("copied")),
        about: "Each list was an Array, a message kept the class it was passed with, and copy! put another collection there."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def messages: #{MESSAGES}\nend\n")
      probe.accepts "desk.messages.join(\", \")", desk: "::Desk", as: "::String"
      probe.refuses "desk.messages", desk: "::Desk", as: "::String"
    end
  end
end
