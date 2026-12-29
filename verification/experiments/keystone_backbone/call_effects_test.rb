# frozen_string_literal: true

require "minitest/autorun"
require_relative "call_effects"

class CallEffectsTest < Minitest::Test
  ID = "v:::Shop@item"

  def model(helper)
    CallEffects.new(<<~RUBY)
      class Product
        def tick; @price; end
      end
      class Shop
        def clear; @item = nil; end
        def helper; #{helper}; end
        def run
          @item = Product.new
          @item.tick
          helper
          @item.price
        end
      end
    RUBY
  end

  def test_critical_pair
    flow = model("true")
    targets = flow.critical(ID)
    assert_equal [1], targets.keys
    assert_equal %i[tick helper], targets[1].keys.map(&:name)
    counts = Hash.new(0)
    flow.measure(counts)
    assert_equal 1, counts[:recovered]
    assert_equal 1, counts[:both]
    assert_equal 2, counts[:forward]
  end

  def test_no_claim_for_missing_dispatch_or_reentrant_write
    { "clear" => :nested_write, "@item = nil" => :write, "helper" => :opaque,
      "callback" => :opaque, "yield" => :opaque }.each do |body, result|
      flow = model(body)
      assert_equal result, flow.effect(["::Shop", false, "helper"], :@item)
      counts = Hash.new(0)
      flow.measure(counts)
      assert_equal 0, counts[:recovered]
    end
  end
end
