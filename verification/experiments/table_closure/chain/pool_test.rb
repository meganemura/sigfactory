# frozen_string_literal: true

require "minitest/autorun"
require_relative "pool"

class PoolTest < Minitest::Test
  def test_own_write_in_an_unshared_child
    scan = Chain::Pool.new
    scan.scan(Prism.parse(<<~RUBY).value)
      class Base
        def prepare; @item = source; end
      end
      class Shop < Base
        def buy; @item; end
      end
      class Store < Base
        def buy; @item; end
      end
      class Market < Shop
        def replace; @item = other; end
      end
    RUBY
    modules = %w[Shop Store].to_h do |name|
      [name, { "class" => true, "objects" => [name, "Base"], "methods" => { "buy" => ["/app/shop.rb", 1, "buy"] } }]
    end
    modules["Market"] = { "class" => true, "objects" => %w[Market Shop Base], "methods" => {} }
    counts = scan.audit_pool(modules)[:lexical]
    assert_equal 1, counts[:same]
    assert_equal 1, counts[:expanded]
    assert_equal 2, counts[:union]
    modules["Market"]["methods"]["buy"] = ["/app/shop.rb", 2, "buy"]
    counts = scan.audit_pool(modules)[:lexical]
    assert_equal 2, counts[:same]
    assert_equal 1, counts[:extra_under_override]
  end

  def test_unknown_context
    assert_equal :no_receiver, Chain::Pool.pool([], [:source])
    assert_equal :no_writer, Chain::Pool.pool([[:shop, true, []]], [:source])
    assert_equal :uncertain, Chain::Pool.pool([[:shop, false, [:source]]], [:source])
  end
end
