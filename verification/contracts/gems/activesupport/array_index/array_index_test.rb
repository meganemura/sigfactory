# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "array_index"
require_relative "../../../../pipeline/chain"

class ArrayIndexTest < Minitest::Test
  include Contracts::ContractCase

  CONTRACT = Contracts::ArrayIndex
  SOURCES = { "lib/active_support/core_ext/enumerable.rb" => { gem: "activesupport-0.0.0", sha256: "f" * 64 } }.freeze

  def test_values_and_keys
    text, report = written("array_index", sources: SOURCES, seen: { results: CONTRACT::SEEN })
    assert report[:written]
    assert_equal 2, CONTRACT.probe(text, report)
  end

  def test_missing_run
    assert_equal ["", { unresolved: "no conformance ran" }], written("array_index")
  end

  def test_first_value_winning_is_refused
    assert_raises(RuntimeError) { written("array_index", sources: SOURCES, seen: { results: %w[empty next first Enumerator] }) }
  end

  def test_certificate
    assert_certificate("first wins" => { results: %w[empty next first Enumerator] },
                       "wrong element" => { type: CONTRACT::TYPE.sub("Hash[K, E]", "Hash[K, K]") },
                       "wrong overload order" => { type: CONTRACT::TYPE.split(" | ").reverse.join(" | ") }) do |results: CONTRACT::SEEN, type: CONTRACT::TYPE|
      signatures = "class ::Array[unchecked out E]\n  def index_by: #{type}\nend\n"
      certified("array_index", report: { "observations" => { "results" => results } }, signatures:)
    end
  end
end
