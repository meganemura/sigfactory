# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ErrorMessages < Contract
    about "ActiveModel::Errors#full_messages maps the error collection to an Array."
    after "model_errors"
    stands_on "activemodel",
      "lib/active_model/errors.rb" => [
        "ActiveModel::Errors#initialize: @errors = []",
        "ActiveModel::Errors#initialize_dup: @errors = other.errors.deep_dup",
        "ActiveModel::Errors#copy!: @errors = other.errors.deep_dup",
        "ActiveModel::Errors#full_messages: @errors.map(&:full_message)"
      ]
    at_run_time "@errors", assumed: "The library keeps an Array with standard map and deep_dup. An application copy! can replace the collection, so withdraw on that writer."
    assumes "No gem replaces the error collection or changes Array#map or deep_dup on it."
    observed_by "error_messages_conformance", on: :archives

    gives "ActiveModel::Errors#full_messages", "() -> ::Array[untyped]",
      by: %w[ActiveModel::Errors#initialize ActiveModel::Errors#initialize_dup ActiveModel::Errors#copy! ActiveModel::Errors#full_messages],
      keeps: "@errors", writers: ["copy!", "initialize_dup"], closed: true

    def self.write(page)
      page.observed(empty: true, duplicate: true, heterogeneous: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[empty duplicate heterogeneous].map { (seen.fetch(_1) == true).to_s },
        about: "Empty, duplicated and mixed collections all produced arrays."
    end
  end
end
