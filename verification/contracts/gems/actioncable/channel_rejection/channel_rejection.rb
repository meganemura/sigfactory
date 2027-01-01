# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ChannelRejection < Contract
    about "A channel rejects a subscription by assigning true to its rejection flag."
    stands_on "actioncable", "lib/action_cable/channel/base.rb" => [
      "ActionCable::Channel::Base#reject: @reject_subscription = true"
    ]
    at_run_time "the earlier rejection flag", free: "the assignment overwrites the flag without reading it"
    observed_by "channel_rejection_conformance"

    gives "ActionCable::Channel::Base#reject", "() ?{ (untyped) -> untyped } -> true", by: "ActionCable::Channel::Base#reject"
    SEEN = %w[true true true].freeze

    def self.write(page)
      page.observed(results: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      lean.decide "agrees", lean.list(results.map { lean.string(_1) }), lean.string(gives.fetch(0).fetch(:type)),
        about: "The assignment returns true on a fresh channel, a repeated call and a call with a block."
    end

    def self.examples(_probe, _report) = nil
  end
end
