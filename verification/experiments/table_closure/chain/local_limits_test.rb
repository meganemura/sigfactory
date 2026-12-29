# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_limits"

class LocalLimitsTest < Minitest::Test
  def reason(body)
    scan = Chain::LocalLimits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; def sell; #{body}; end; end").value)
    scan.build
    scan.graph.rows.fetch("m:::Shop#sell").select { _1.stop == :local_binding }.map { scan.reason(_1) }
  end

  def test_multiple_writes_and_guarded_assignment
    assert_equal [:multiple_writes], reason("x = 1; x = nil if flag; x")
    assert_equal [:send_value], reason("x = fetch if flag; x")
    assert_empty reason("x = 1; x")
  end
end
