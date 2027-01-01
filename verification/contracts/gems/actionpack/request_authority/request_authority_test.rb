# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_authority"
require_relative "../../../../pipeline/chain"

class RequestAuthorityTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::RequestAuthority
  BEFORE = "module ::ActionDispatch\nend\nmodule ::ActionDispatch::Http\nend\nmodule ::ActionDispatch::Http::URL\nend\n"
  SOURCES = { "lib/action_dispatch/http/url.rb" => { gem: "actionpack-0.0.0", sha256: "f" * 64 } }.freeze

  def test_calls_and_ignored_block
    text, report = written("request_authority", text: BEFORE, sources: SOURCES, seen: { authorities: CONTRACT::SEEN })
    assert report[:written]
    assert_equal 2, CONTRACT.probe(text, report)
  end

  def test_no_observations
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("request_authority", text: BEFORE)
  end

  def test_different_authority
    assert_raises(RuntimeError) { written("request_authority", text: BEFORE, sources: SOURCES, seen: { authorities: ["wrong"] }) }
  end

  def test_certificate
    assert_certificate("missing authority" => { authorities: CONTRACT::SEEN.take(1) }, "nullable" => { type: "::String?" }) do |authorities: CONTRACT::SEEN, type: "::String"|
      signatures = BEFORE + "module ::ActionDispatch::Http::URL\n  def host_with_port: () -> #{type}\nend\n"
      certified("request_authority", report: { "observations" => { "authorities" => authorities } }, signatures:)
    end
  end
end
