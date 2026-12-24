# frozen_string_literal: true

# What the contract gives the gem: a Hash from each serializable_hash and
# from as_json. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "serialized_hashes"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class SerializedHashesTest < Minitest::Test
  include Contracts::ContractCase

  SOURCES = { "lib/active_model/serialization.rb" => { gem: "activemodel-0.0.0", sha256: "f" * 64 } }.freeze

  def test_the_gem_gets_a_hash
    assert_equal [*Contracts::SerializedHashes::CHAIN, "ActiveModel::Serializers::JSON#as_json"].map { [_1, "(?untyped) -> ::Hash[untyped, untyped]"] },
      Contracts::SerializedHashes.gives.map { _1.values_at(:method, :type) }
  end

  # A module that answers ahead of Active Model's takes its type, and every
  # other one falls with it.
  def test_each_stands_on_the_last_one
    Contracts::SerializedHashes.gives.each { assert_includes _1[:by], "ActiveModel::Serialization#serializable_hash" }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("serialized_hashes", text: "class ::Parcel\nend\n", sources: {}, seen: { gave: Contracts::SerializedHashes::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end

  def test_the_checker_holds_the_uses_of_the_examples
    text, report = written("serialized_hashes", text: "class ::Parcel\nend\n", sources: SOURCES, seen: { gave: Contracts::SerializedHashes::SEEN })
    assert_equal 1, Contracts::SerializedHashes.probe(text, report.merge(written: true))
  end
end
