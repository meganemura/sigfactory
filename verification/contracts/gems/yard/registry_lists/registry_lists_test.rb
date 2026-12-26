# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "registry_lists"
require_relative "../../../../pipeline/chain"

class RegistryListsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/yard/registry.rb" => { gem: "yard-0.0.0", sha256: "a" * 64 }, "lib/yard/registry_store.rb" => { gem: "yard-0.0.0", sha256: "b" * 64 } }.freeze
  SEEN = { lists: Contracts::RegistryLists::SEEN }.freeze

  def test_the_pipeline_only_checks_the_observation
    text, report = written("registry_lists", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 1, Contracts::RegistryLists.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("registry_lists", text: BEFORE, sources: SOURCES, seen: SEEN.merge(lists: SEEN[:lists].merge("no type" => ["Hash", 2]))) }
  end
end
