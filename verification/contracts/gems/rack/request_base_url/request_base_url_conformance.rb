# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("request_base_url", application: false, plan: :required) do |check|
  require "rack/request"
  require "rack/mock_request"
  check.holds("Rack's helper owns base_url and accepts no arguments") do
    method = Rack::Request.instance_method(:base_url)
    method.owner == Rack::Request::Helpers && method.parameters.empty?
  end
  urls = check.observing do
    ["http://example.org/path?q=x", "https://example.org:8443/path"].map do |url|
      request = Rack::Request.new(Rack::MockRequest.env_for(url))
      value = request.base_url { raise "unexpected yield" }
      check.holds("base_url gives a String") { value.instance_of?(String) }
      value
    end
  end
  check.saw(urls:)
end
