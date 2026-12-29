# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_roots"

class LocalRootsTest < Minitest::Test
  def kind(params,body)
    node = Prism.parse("def sell(#{params}); #{body}; end").value.statements.body.first
    Chain::LocalRoots.local_kind(node,node.body.body.last)
  end

  def test_local_origins
    assert_equal :formal, kind("item","item.price.to_s")
    assert_equal :complex, kind("item","item = cart; item.price")
    assert_equal :prior, kind("","item = cart; item")
    assert_equal :conditional, kind("","item = cart if ready?; item")
    assert_equal :complex, kind("","item, other = cart; item")
    assert_nil kind("","@cart.price")
  end
end
