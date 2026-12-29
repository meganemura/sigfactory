# frozen_string_literal: true

require "minitest/autorun"
require_relative "inner_contracts"

class InnerContractsTest < Minitest::Test
  def test_only_matching_owners_are_connected
    g = Chain::Graph.new
    modules = { "Shop" => { "objects" => ["Shop"], "methods" => {
      "price" => ["shop.rb", 1, "price"], "sale" => ["shop.rb", 2, "price"]
    } } }
    demands = %w[price sale absent].to_h do |name|
      g.add(name, :return, stop: :receiver)
      [name, [[nil, "value", :call_node, ["::Shop", false, name]]]]
    end
    run = [g, [], demands.keys, Set.new, demands]
    Chain::InnerContracts.new.connect(g, run[3], demands, modules)
    assert_equal 1, run[3].size
    assert_equal :additional, demands["price"].first.last
    assert_nil demands["sale"].first.first
    assert_nil demands["absent"].first.first
    assert_equal 1, Chain::InnerContracts.plan([run]).last[:review]
    cut = Chain::InnerContracts.restrict([run], [:additional])
    assert_equal 3, Chain::InnerContracts.plan(cut).last[:unmapped]
    assert_equal 1, Chain::InnerContracts.ready([run], [[0, run[3].first]]).size
  end
end
