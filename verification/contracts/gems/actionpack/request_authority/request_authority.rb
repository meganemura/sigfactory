# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class RequestAuthority < Contract
    about "Action Dispatch interpolates the request host and port suffix into a String."
    after "request_and_response"
    OWNER = "ActionDispatch::Http::URL"
    TYPE = "() ?{ (untyped) -> untyped } -> ::String"
    stands_on "actionpack", "lib/action_dispatch/http/url.rb" => [
      'ActionDispatch::Http::URL#host_with_port: "#{host}#{port_string}"'
    ]
    at_run_time "host and port suffix", free: "the final interpolation makes a String even when the components are not Strings"
    observed_by "request_authority_conformance"
    assumes "dispatch reaches the reviewed Action Dispatch method"
    gives "ActionDispatch::Http::URL#host_with_port", TYPE, by: ["ActionDispatch::Http::URL#host_with_port"]

    SEEN = ["example.org", "example.org:8443", "[::1]:8080"].freeze

    def self.write(page)
      page.observed(authorities: SEEN)
      page.add("module ::ActionDispatch\nend\nmodule ::ActionDispatch::Http\nend\nmodule ::ActionDispatch::Http::URL\n  def host_with_port: #{TYPE}\nend\n")
    end

    def self.certify(lean, report, signatures)
      authorities = report.fetch("observations").fetch("authorities")
      lean.decide "agrees", lean.list(authorities.map { lean.string(_1) }), lean.string(signatures.returns(OWNER, "host_with_port").to_s),
        about: "the observed authorities match the interpolations and the written result is String."
    end

    def self.examples(probe, _report)
      request = "::ActionDispatch::Http::URL"
      probe.accepts "request.host_with_port", request:, as: "::String"
      probe.accepts "request.host_with_port { 42 }", request:, as: "::String"
      probe.refuses "request.host_with_port", request:, as: "::Integer"
      probe.refuses "request.host_with_port(1)", request:, as: "::String", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
