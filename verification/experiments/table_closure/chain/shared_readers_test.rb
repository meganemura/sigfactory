# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_readers"

class SharedReadersTest < Minitest::Test
  def test_counterfactual_keeps_primary_evidence
    reader = Object.new
    evidence = Set["Shop",:unknown].freeze
    reader.define_singleton_method(:candidates) { |key| evidence if key == "cached" }
    probe = Chain::SharedReaders.allocate
    probe.instance_variable_set(:@reader,reader)
    probe.instance_variable_set(:@scan,Chain::CallShapes.new)
    probe.instance_variable_set(:@cache,{})
    assert_equal Set["Shop"],probe.flow(["cached"])
    assert_equal Set[:unknown],probe.flow(["unknown"])
    assert_includes evidence,:unknown
  end
end
