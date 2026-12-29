# frozen_string_literal: true

require "minitest/autorun"
require_relative "join_stores"

class JoinStoresTest < Minitest::Test
  def test_write_count
    tree = Prism.parse("class Shop; def load; @x = a || b; @y ||= c; @y = d; end; end").value
    stores = Chain::JoinStores.new.index_writes(tree)
    assert_equal 1,stores.fetch("v:::Shop@x").size
    assert_equal 2,stores.fetch("v:::Shop@y").size
  end
end
