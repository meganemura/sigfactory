# frozen_string_literal: true

# Lean takes how each call of the conformance ended, and refuses each change.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "recognized_paths"

class RecognizedPathsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "paths" => Contracts::RecognizedPaths::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_the_ends_and_refuses_each_change
    assert_certificate(
      "a path that gives nothing" => { a_path: "nothing" },
      "a path of an engine that raises" => { a_path_of_an_engine: "raised" },
      "a path no route takes that gives a hash" => { a_path_no_route_takes: "hash" }
    ) { |**changed| certified("recognized_paths", report: report(**changed), signatures: "") }
  end
end
