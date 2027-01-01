# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "file_fixtures"

class FileFixturesTest < Minitest::Test
  include Contracts::ContractCase

  def test_only_the_gem_declares_the_path
    assert_equal [["ActiveSupport::Testing::FileFixtures#file_fixture", "(untyped fixture_name) ?{ (untyped) -> untyped } -> ::Pathname"]],
      Contracts::FileFixtures.gives.map { _1.values_at(:method, :type) }
    text, report = written("file_fixtures", text: "", sources: {}, seen: { ends: Contracts::FileFixtures::SEEN })
    assert_equal "", text
    refute report.key?(:unresolved)
  end
end
