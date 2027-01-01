# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_base_url"
require_relative "../../../../pipeline/chain"

class RequestBaseUrlTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RequestBaseUrl
  BEFORE = "module ::Rack\nend\nclass ::Rack::Request\nend\nmodule ::Rack::Request::Helpers\nend\n"
  SOURCES = { "lib/rack/request.rb" => { gem: "rack-0.0.0", sha256: "f" * 64 } }.freeze

  def test_calls_and_ignored_block
    text, report = written("request_base_url", text: BEFORE, sources: SOURCES, seen: { urls: CONTRACT::SEEN })
    assert report[:written]
    assert_equal 2, CONTRACT.probe(text, report)
  end

  def test_no_observations
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("request_base_url", text: BEFORE)
  end

  def test_different_authority
    assert_raises(RuntimeError) { written("request_base_url", text: BEFORE, sources: SOURCES, seen: { urls: ["wrong"] }) }
  end

  def test_certificate
    assert_certificate("missing origin" => { urls: CONTRACT::SEEN.take(1) }, "nullable" => { type: "::String?" }) do |urls: CONTRACT::SEEN, type: "::String"|
      signatures = BEFORE + "module ::Rack::Request::Helpers\n  def base_url: () -> #{type}\nend\n"
      certified("request_base_url", report: { "observations" => { "urls" => urls } }, signatures:)
    end
  end
end
