# frozen_string_literal: true

# The contract of what a controller's send_file gives when it returns: the
# body that the response made for the path. README.md beside this file says
# what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type. It loads no gem; sent_files_conformance.rb loads Action Pack.

require_relative "../../../contract"

module Contracts
  class SentFiles < Contract
    about "A controller's send_file gives the file body that its response made for the path."
    after "controller_responses"

    # The instrumented send_file answers first and gives what its block
    # gave, as redirect_to's does. Data streaming's ends with the response's
    # send_file, which ends by assigning a new body to its stream.
    stands_on "actionpack",
      "lib/action_controller/metal/instrumentation.rb" => [
        "ActionController::Instrumentation#send_file: ActiveSupport::Notifications.instrument(\"send_file.action_controller\",",
        "ActionController::Instrumentation#send_file: super"
      ],
      "lib/action_controller/metal/data_streaming.rb" => ["ActionController::DataStreaming#send_file: response.send_file path"],
      "lib/action_dispatch/http/response.rb" => ["ActionDispatch::Response#send_file: @stream = FileBody.new(path)"],
      "lib/action_controller/metal.rb" => ["ActionController::Metal#initialize: @_response = nil",
        "ActionController::Metal#set_response!: @_response = response",
        "ActionController::Metal#response=: set_response!(response)", "ActionController::Metal#dispatch: set_response!(response)"]
    at_run_time "@_response", assumed: "a controller sends a file inside a request, where dispatch gave it an ActionDispatch::Response"
    observed_by "sent_files_conformance"

    # through: the controller's response, whose public writers are in the
    # reader's row: an app that gives a controller a response of its own
    # takes this type away with the reader's.
    BODY = "ActionDispatch::Response::FileBody"
    gives "ActionController::Instrumentation#send_file", "(untyped path, ?untyped options) -> ::#{BODY}",
      by: ["ActionController::Instrumentation#send_file", "ActionController::DataStreaming#send_file", "ActionDispatch::Response#send_file"],
      through: "ActionController::Metal#response", calls: ["ActionController::DataStreaming#send_file"], makes: BODY, closed: true

    # What the conformance must see: the class of what each call gave, and
    # whether the response streams that very object.
    SEEN = { "plain" => [BODY, true], "typed" => [BODY, true], "missing" => ["ActionController::MissingFile", false] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    # Lean runs the three defs on its model and holds the rows to it.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      row = ->(name) { seen.fetch(name).then { |given, same| lean.tuple(lean.string(given), same ? "true" : "false") } }
      lean.decide "agrees", lean.string(BODY), lean.list(%w[plain typed].map(&row)), row.("missing"),
        about: "Each send_file that returned gave the body its response streams, and one for a missing file raised."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  include ActionController::Instrumentation\nend\n" \
        "module ActionDispatch\n  class Response\n    class FileBody\n      def to_path: () -> untyped\n    end\n  end\nend\n" \
        "module ActionController\n  module Instrumentation\n    def send_file: (untyped path, ?untyped options) -> ::#{BODY}\n  end\nend\n")
      probe.accepts "desk.send_file(\"label.png\", type: \"image/png\")", desk: "::Desk", as: "::#{BODY}"
      probe.refuses "desk.send_file(\"label.png\")", desk: "::Desk", as: "::String"
    end
  end
end
