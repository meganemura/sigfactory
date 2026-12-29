# frozen_string_literal: true

require "minitest/autorun"
require_relative "formal_limits"

class FormalLimitsTest < Minitest::Test
  def classes(body)
    scan = Chain::FormalLimits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse("class Shop; #{body}; end").value)
    scan.build
    scan.classify(scan.graph).values.tally
  end

  def test_packaging_and_defaults
    assert_equal({ rest: 1, keyword_rest: 1, block: 1 }, classes("def sell(*xs, **opts, &b); end"))
    body = "def sell(x = 2, price: 3); end; def run; sell(price: nil); end"
    assert_empty classes(body) # Already linked by the existing binding pass.
  end

  def test_no_default_when_unseen_or_forwarded
    assert_equal({ unseen: 1 }, classes("def sell(x = 2); end"))
    body = "def sell(x = 2); end; def run; sell; sell(*args); end"
    assert_equal({ unsupported: 1 }, classes(body))
  end

  def test_review_replaces_only_the_selected_barrier
    g = Chain::Graph.new
    id = "p:::Shop#sell(x)"
    g.add(id, :pass, stop: :parameter_shape)
    data = [[g, [id], Set.new, Set.new, [], { id => :compatible }]]
    assert_raises(RuntimeError) { Chain::ViewLimits.paid(data) }
    copy, _, _, fees = Chain::ViewLimits.paid(data, stop: :parameter_shape).first
    model = Chain::Minimum.new(copy)
    assert_empty model.close([])
    assert_includes model.close(fees), id
  end
end
