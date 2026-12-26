# frozen_string_literal: true

# Sends each kind of request with the locked GitHubBub to answers that
# Excon keeps in memory, so nothing leaves the process, and hands the
# contract the class of each value, what a token check gives for each
# status, and what a response says of its page.

require_relative "../../../conformance"

Contracts::Conformance.run("git_hub_responses", on: :archives, dependencies_of: %w[git_hub_bub excon]) do |check|
  require "git_hub_bub"
  Excon.defaults[:mock] = true

  answering = lambda do |status, &block|
    Excon.stubs.clear
    Excon.stub({}, { status:, body: "{}" })
    block.call
  end
  shown = ->(value) { [false, nil].include?(value) ? value.inspect : value.class.name }

  requests = %w[get head post put patch delete].to_h do |name|
    [name, answering.call(200) { shown.call(check.observing { GitHubBub.public_send(name, "repos", { page: 1 }) }) }]
  end
  tokens = [200, 404, 500].to_h { |status| [status.to_s, answering.call(status) { shown.call(check.observing { GitHubBub.valid_token?("sample") }) }] }

  link = ->(rel, page) { %(<https://api.example.com/repos?page=#{page}>; rel="#{rel}") }
  pages = { "no links" => [], "a next page alone" => [link.call("next", 2)],
            "a next page before the last" => [link.call("next", 2), link.call("last", 3), link.call("first", 1)],
            "a next page behind the last" => [link.call("next", 4), link.call("last", 3), link.call("first", 1)] }.transform_values do |links|
    response = GitHubBub::Response.new(headers: { "Link" => links.join(",") })
    check.observing { [response.last_page?, response.first_page?] }.map { shown.call(_1) == "TrueClass" ? "true" : shown.call(_1) }
  end
  check.saw(requests:, tokens:, pages:)

  check.holds("an error in every try comes out") do
    Excon.stubs.clear
    Excon.stub({}, ->(_) { raise IOError, "sample" })
    GitHubBub.get("repos")
    false
  rescue Excon::Error, IOError
    true
  end
  check.holds("retry gives false for no element, which the gate leaves out") { 0.times.retry { 1 } == false && 2.times.retry { 1 } == 1 }
end
