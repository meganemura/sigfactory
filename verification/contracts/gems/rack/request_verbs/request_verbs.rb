# frozen_string_literal: true

# The contract of the questions about a request's verb: get?, head?, post?,
# put?, patch?, delete?, options?, and trace? give true or false. README.md
# beside this file says what it stands on.
#
# Boundary: this file writes signatures and names what the conformance
# must see. It loads no gem of the application;
# request_verbs_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class RequestVerbs < Contract
    about "The verb of a request: get?, head?, post?, put?, patch?, delete?, options?, and trace? give true or false."
    after "core_ext"

    OWNER = "Rack::Request::Helpers"
    VERBS = %w[get head post put patch delete options trace].freeze
    QUESTIONS = VERBS.map { "#{_1}?" }.freeze
    # Each compares the verb with a String constant. Rails gives a verb only
    # where its table of verbs, whose keys are Strings, holds it.
    stands_on "rack",
      "lib/rack/request.rb" => [
        "Rack::Request::Helpers#get?: def get?;     request_method == GET     end",
        "Rack::Request::Helpers#head?: def head?;    request_method == HEAD    end",
        "Rack::Request::Helpers#post?: def post?;    request_method == POST    end",
        "Rack::Request::Helpers#put?: def put?;     request_method == PUT     end",
        "Rack::Request::Helpers#patch?: def patch?;   request_method == PATCH   end",
        "Rack::Request::Helpers#delete?: def delete?;  request_method == DELETE  end",
        "Rack::Request::Helpers#options?: def options?; request_method == OPTIONS end",
        "Rack::Request::Helpers#trace?: def trace?;   request_method == TRACE   end"
      ]
    stands_on "actionpack",
      "lib/action_dispatch/http/request.rb" => [
        "ActionDispatch::Request#initialize: @request_method    = nil",
        "ActionDispatch::Request#request_method=: @request_method = set_header(\"REQUEST_METHOD\", request_method)",
        "ActionDispatch::Request#request_method: @request_method ||= check_method(super)",
        "ActionDispatch::Request#check_method: HTTP_METHOD_LOOKUP[name] || raise(ActionController::UnknownHttpMethod, \"\#{name}, accepted HTTP methods are \#{HTTP_METHODS.to_sentence(locale: false)}\")"
      ]
    at_run_time "REQUEST_METHOD of the env", guarded: "Rails raises for a verb that its table does not hold, so the verb it compares is a String or nil"
    # It asks all eight of a request of each verb, and sees that Rails refuses
    # a verb that is no String.
    observed_by "request_verbs_conformance"
    assumes "nothing replaces == of a String, and no class below String that a request gets for its verb has another"

    TYPE = "() -> bool"
    QUESTIONS.each do |question|
      gives "#{OWNER}##{question}", TYPE, by: ["#{OWNER}##{question}", "ActionDispatch::Request#initialize", "ActionDispatch::Request#request_method", "ActionDispatch::Request#request_method=",
        "ActionDispatch::Request#check_method"],
        calls: ["ActionDispatch::Request#request_method"], variables: ["@request_method"]
    end

    # What the conformance must see: for the request of each verb, which
    # questions gave true, and that no question gave another value than true
    # or false; and that a verb that is no String was refused.
    SEEN = { "yes" => QUESTIONS.to_h { [_1.delete_suffix("?"), [_1]] }, "bools" => true, "refused" => true }.freeze

    def self.write(page)
      page.observed(**SEEN)
      # The names around it come first: where no other contract declares them,
      # the signature would name a class that it does not hold.
      page.add("module ::Rack\nend\nclass ::Rack::Request\nend\nmodule ::#{OWNER}\n#{QUESTIONS.map { "  def #{_1}: #{TYPE}\n" }.join}end\n")
    end

    # RequestVerbs.lean holds the questions that gave true for each verb to
    # the comparison, and the written returns to bool.
    def self.certify(lean, report, signatures)
      seen = report.fetch("observations")
      rows = seen.fetch("yes").map { |verb, gave| lean.tuple(lean.string(verb.upcase), lean.list(gave.map { lean.string(_1.delete_suffix("?").upcase) })) }
      written = QUESTIONS.map { lean.string(signatures.returns(OWNER, _1).to_s) }
      lean.decide "agrees", lean.list(rows), lean.list(written), about: "one question gave true for each verb, the one of its name, and each written return is bool."
    end

    def self.examples(probe, _report)
      request = "::Rack::Request::Helpers"
      probe.accepts "request.get? || request.head?", request:, as: "bool"
      probe.refuses "request.post?", request:, as: "nil"
      probe.refuses "request.get?(1)", request:, as: "bool", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
