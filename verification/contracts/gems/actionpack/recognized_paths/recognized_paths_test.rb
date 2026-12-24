# frozen_string_literal: true

# What the contract gives the gem: a Hash with no nil. It puts nothing on
# the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "recognized_paths"

class RecognizedPathsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_a_hash
    assert_equal %w[ActionDispatch::Routing::RouteSet Rails::Engine::LazyRouteSet].map { ["#{_1}#recognize_path", "(untyped path, ?untyped environment) -> ::Hash[untyped, untyped]"] },
      Contracts::RecognizedPaths.gives.map { _1.values_at(:method, :type) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("recognized_paths", text: "class ::Parcel\nend\n", sources: {}, seen: { paths: Contracts::RecognizedPaths::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
