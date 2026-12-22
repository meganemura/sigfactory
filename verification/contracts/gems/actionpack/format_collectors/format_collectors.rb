# frozen_string_literal: true

# The contract of the object respond_to hands to its block: the collector
# that `format.html` and `format.json` are called on. README.md beside
# this file says what it stands on.
#
# Boundary: this file names the method and its body, and nothing of the
# application. It loads no gem; format_collectors_conformance.rb calls it
# on the bundle's own Action Pack.

require_relative "../../../contract"

module Contracts
  class FormatCollectors < Contract
    about "The block of a controller's respond_to gets a collector of formats that respond_to made for this call."

    stands_on "actionpack",
      "lib/action_controller/metal/mime_responds.rb" => [
        "ActionController::MimeResponds#respond_to: collector = Collector.new(mimes, request.variant)",
        "ActionController::MimeResponds#respond_to: yield collector if block_given?"
      ]
    at_run_time "the formats registered", free: "They say which methods the collector has. The gem reads those from the booted app."
    observed_by "format_collectors_conformance"

    # The result stays untyped: it is what the block of the format gives.
    gives "ActionController::MimeResponds#respond_to",
      "(*untyped) { (::ActionController::MimeResponds::Collector) -> untyped } -> untyped | (*untyped) -> untyped",
      by: ["ActionController::MimeResponds#respond_to"], makes: "ActionController::MimeResponds::Collector", closed: true

    # What the block got in two calls on one controller: the class of the
    # object, and whether the second call made a new one.
    SEEN = { calls: { "plain" => "ActionController::MimeResponds::Collector", "variant" => "ActionController::MimeResponds::Collector" }, again: true }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean runs the calls on its model, where each makes the object it gives.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      calls = seen.fetch("calls")
      lean.decide "agrees", lean.string("ActionController::MimeResponds::Collector"), lean.list(%w[plain variant].map { lean.string(calls.fetch(_1)) }), seen.fetch("again") ? "true" : "false",
        about: "Each call of respond_to gave its block a collector that the call made."
    end

    def self.examples(_probe, _report) = nil
  end
end
