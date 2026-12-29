# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_site"

class SharedSiteTest < Minitest::Test
  def candidates(call)
    scan = Chain::SharedSite.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    tree = Prism.parse("class Shop; def sell(x); x; end; def run; @cart.#{call}; end; end").value
    scan.scan(tree)
    scan.build
    g = scan.graph
    id = "m:::Shop#run"
    requests = g.rows.fetch(id).select { _1.stop == :receiver }.map { scan.receivers.fetch(_1) }
    scan.matches(g,g,{ id => requests })
  end

  def test_only_the_matching_send_step
    matches = candidates("sell(3).total")
    assert_equal ["p:::Shop#sell(x)"], matches.keys
    assert_equal Set['review:["m:::Shop#run",0,0]'], matches.values.first
    assert_empty candidates("sell.total")
    assert_empty candidates("sell(*args).total")
  end
end
