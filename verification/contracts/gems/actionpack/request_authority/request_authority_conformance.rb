# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("request_authority", application: false, plan: :required) do |check|
  require "action_dispatch"
  require "rack/mock_request"
  check.holds("The URL module owns host_with_port and accepts no arguments") do
    method = ActionDispatch::Request.instance_method(:host_with_port)
    method.owner == ActionDispatch::Http::URL && method.parameters.empty?
  end
  authorities = check.observing do
    ["http://example.org/path?q=x", "https://example.org:8443/path", "http://[::1]:8080/"].map do |url|
      request = ActionDispatch::Request.new(Rack::MockRequest.env_for(url))
      value = request.host_with_port { raise "unexpected yield" }
      check.holds("host_with_port gives a String") { value.instance_of?(String) }
      value
    end
  end
  check.saw(authorities:)
end
