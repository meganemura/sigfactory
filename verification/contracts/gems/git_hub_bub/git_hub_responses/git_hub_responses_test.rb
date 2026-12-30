# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "git_hub_responses"
require_relative "../../../../pipeline/chain"

class GitHubResponsesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/git_hub_bub.rb" => { gem: "git_hub_bub-0.0.0", sha256: "a" * 64 } }.freeze
  SEEN = Contracts::GitHubResponses::SEEN.transform_keys(&:to_sym)

  def test_the_pipeline_only_checks_the_observation
    text, report = written("git_hub_responses", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 2, Contracts::GitHubResponses.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    seen = SEEN.merge(requests: SEEN[:requests].merge("get" => "false"))
    assert_raises(RuntimeError) { written("git_hub_responses", text: BEFORE, sources: SOURCES, seen:) }
  end

  def test_every_request_waits_for_the_gate
    gated, free = Contracts::GitHubResponses.gives.partition { _1[:expands] == "retried_requests" }
    assert_equal 7, gated.size
    assert_equal %w[GitHubBub::Response#last_page? GitHubBub::Response#first_page?], free.map { _1[:method] }
  end

  def test_the_shipped_types_hold_what_the_conformance_saw
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#get", [SEEN[:requests].fetch("get")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#head", [SEEN[:requests].fetch("head")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#post", [SEEN[:requests].fetch("post")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#put", [SEEN[:requests].fetch("put")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#patch", [SEEN[:requests].fetch("patch")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#delete", [SEEN[:requests].fetch("delete")]
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::<<self#valid_token?", SEEN[:tokens].values
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::Response#first_page?", SEEN[:pages].values.flatten
    assert_shipped_type_holds "git_hub_responses", "GitHubBub::Response#last_page?", SEEN[:pages].values.flatten
  end
end
