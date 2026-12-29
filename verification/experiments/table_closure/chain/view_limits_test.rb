# frozen_string_literal: true

require "minitest/autorun"
require_relative "view_limits"

class ViewLimitsTest < Minitest::Test
  def test_markup_comments_and_invalid_ruby_do_not_supply_a_call
    template = "sell(1) <%# sell(2) %> <%= sell(3) %>"
    calls = Chain::ViewLimits.calls(template)
    assert_equal [:sell], calls.map(&:name)
    assert_equal "3", calls.first.arguments.arguments.first.slice
    assert_empty Chain::ViewLimits.calls("<%= sell( %>")
  end

  def test_names_only_screen
    ids = %w[sell buy other].map { |name| "p:::Shop##{name}(x)" }
    groups = Chain::EntryLimits.screen(ids, Set["sell"], Set["sell", "buy"])
    assert_equal %i[view_token support_token no_token], groups.values
  end

  def test_optimistic_check_is_shared_across_parameters
    g = Chain::Graph.new
    ids = %w[x y].map { |name| "p:::Shop#sell(#{name})" }
    ids.each { |id| g.add(id, :pass, stop: :no_visible_call) }
    groups = ids.to_h { |id| [id,:compatible] }
    graph, _, _, fees = Chain::ViewLimits.paid([[g, ids, Set.new, Set.new, [], groups]]).first
    assert_equal 1, fees.size
    model = Chain::Minimum.new(graph)
    assert_empty model.close([])
    assert_equal ids.to_set, model.close(fees) - fees
    assert_equal :no_visible_call, g.rows.fetch(ids.first).first.stop
  end
end
