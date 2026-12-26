# frozen_string_literal: true

# What the contract of a request's verb writes on a made-up run, that the
# checker holds the uses its examples name against that text, and that it
# writes nothing when no conformance ran, or when the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_verbs"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class RequestVerbsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "module ::Rack\nend\nclass ::Rack::Request\nend\nmodule ::Rack::Request::Helpers\nend\n"
  SEEN = Contracts::RequestVerbs::SEEN.transform_keys(&:to_sym)
  SOURCES = { "lib/rack/request.rb" => { gem: "rack-0.0.0", sha256: "f" * 64 }, "lib/action_dispatch/http/request.rb" => { gem: "actionpack-0.0.0", sha256: "f" * 64 } }.freeze

  def test_each_question_gives_a_bool
    text, report = written("request_verbs", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert report[:written]
    Contracts::RequestVerbs::QUESTIONS.each { assert_includes text, "  def #{_1}: () -> bool\n" }
    assert_equal Contracts::RequestVerbs.assumptions, report[:assumptions]
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("request_verbs", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal 2, Contracts::RequestVerbs.probe(text, report)
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("request_verbs", text: BEFORE)
  end

  def test_a_verb_that_rails_let_through_stops_the_run
    assert_raises(RuntimeError) { written("request_verbs", text: BEFORE, sources: SOURCES, seen: SEEN.merge(refused: false)) }
  end
end
