# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class RequestBaseUrl < Contract
    about "Rack builds a String for the scheme and authority of a request."
    after "request_verbs"
    OWNER = "Rack::Request::Helpers"
    TYPE = "() ?{ (untyped) -> untyped } -> ::String"
    stands_on "rack", "lib/rack/request.rb" => [
      'Rack::Request::Helpers#base_url: "#{scheme}://#{hostport}"'
    ]
    at_run_time "scheme and authority", free: "the final interpolation makes a String even when the components are not Strings"
    observed_by "request_base_url_conformance"
    assumes "dispatch reaches the reviewed Rack method"
    gives "Rack::Request::Helpers#base_url", TYPE, by: ["Rack::Request::Helpers#base_url"]

    SEEN = ["http://example.org", "https://example.org:8443"].freeze

    def self.write(page)
      page.observed(urls: SEEN)
      page.add("module ::Rack\nend\nclass ::Rack::Request\nend\nmodule ::Rack::Request::Helpers\n  def base_url: #{TYPE}\nend\n")
    end

    def self.certify(lean, report, signatures)
      urls = report.fetch("observations").fetch("urls")
      lean.decide "agrees", lean.list(urls.map { lean.string(_1) }), lean.string(signatures.returns(OWNER, "base_url").to_s),
        about: "the observed origins match the two interpolations and the written result is String."
    end

    def self.examples(probe, _report)
      request = "::Rack::Request::Helpers"
      probe.accepts "request.base_url", request:, as: "::String"
      probe.accepts "request.base_url { 42 }", request:, as: "::String"
      probe.refuses "request.base_url", request:, as: "::Integer"
      probe.refuses "request.base_url(1)", request:, as: "::String", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
