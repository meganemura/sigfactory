# frozen_string_literal: true

require "minitest/autorun"
require_relative "block_checks"
require_relative "caller_checks"

class BlockChecksTest < Minitest::Test
  def test_one_check_for_two_missing_calls_preserves_known_dependency
    g = Chain::Graph.new
    2.times { g.add("m", :return, stop: :complex_call) }
    g.add("m", :read, source: "p")
    g.add("p", :input, stop: :parameter_shape)
    data = [[g, %w[m p], Set.new, Set.new, [], { "m" => :format }]]
    copy, _, _, fees = Chain::BlockChecks.gate(data, :format).first
    assert_equal 1, fees.size
    model = Chain::Minimum.new(copy)
    refute_includes model.close(fees), "m"
    assert_includes model.close(fees | ["p"]), "m"
    assert_equal 2, g.rows["m"].count(&:stop)
  end

  def test_separate_owners
    ids = %w[Shop Market].map { |name| "p:::#{name}#sell(x)" }
    g = Chain::Graph.new
    ids.each { |id| g.add(id, :pass, stop: :no_visible_call) }
    data = [[g, ids, Set.new, Set.new, [], ids.to_h { |id| [id,:compatible] }]]
    assert_equal 1, Chain::ViewLimits.paid(data).first[3].size
    assert_equal 2, Chain::ViewLimits.paid(data, per_definition: true).first[3].size
  end
end
