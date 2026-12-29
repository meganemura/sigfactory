# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_pool"

class QueryPoolTest < Minitest::Test
  def test_shared_producer
    tree = Prism.parse("@shop.items.find_by(id: id)").value
    call = Chain::QueryPool.indirect(tree).fetch(0)
    assert_equal :instance_variable_read_node, Chain::QueryPool.root(call)
    owner = "Shop::GeneratedAssociationMethods"
    modules = { "Shop" => { "objects" => ["Shop", owner], "methods" => {} },
                owner => { "methods" => { "items" => [] } } }
    label = "::Shop | nil"
    check = ->(*types) { Chain::QueryPool.producer(call, types, modules) }
    assert_equal [owner, :items], check.call(label, label)
    assert_nil check.call
    assert_nil check.call(label, nil)
    assert_nil check.call(label, "::Other | nil")
    assert_nil check.call("::Shop | ::Other")
    modules["Shop"]["methods"]["items"] = []
    assert_nil check.call(label)
  end
end
