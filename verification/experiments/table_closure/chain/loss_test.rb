# frozen_string_literal: true

require "minitest/autorun"
require_relative "loss"

class LossTest < Minitest::Test
  def test_guard_and_exit_have_different_roles
    scan = Chain::Annotated.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def label(x, condition, unused)
          audit(unused)
          return x if condition
          x
        end
      end
    RUBY
    scan.build
    scan.candidates
    assert_equal({ "p:::Shop#label(x)" => :result, "p:::Shop#label(condition)" => :guard,
                   "p:::Shop#label(unused)" => :discard }, scan.roles.fetch("m:::Shop#label"))
  end

  def test_direct_loss_downstream_and_cycle
    graph = { x: [], guard: [], result: [:x, :guard], next: [:result], loop: [:x, :loop] }
    kinds = graph.transform_values { :recorded }.merge(result: :control_flow)
    report = Chain::Loss.new(graph).trace([:x], kinds, { result: { guard: :guard, x: :result } })
    assert_equal [1, 1, 1], report.values_at(:direct, :downstream, :cyclic)
    assert_equal [1, 2, 1], report[:kinds][:control_flow]
    assert_equal 2, report[:sensitivity].first.last[:following]
  end

  def test_deleting_last_input_moves_coverage_to_initial
    graph = { input: [], result: [:input], caller: [:result] }
    report = Chain::Loss.new(graph).trace([:input], {}, { result: { input: :guard } })
    assert_equal({grants: 1, initial: 2, decisions: 1, following: 0, added: 0}, report[:sensitivity].first.last)
  end
end
