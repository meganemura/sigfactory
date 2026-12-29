# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_flow"

class ReceiverFlowTest < Minitest::Test
  ID = "v:::Shop@item"

  def flow(body, **opts)
    model = ReceiverFlow.new(<<~RUBY)
      class Shop
        def reset
          @item = nil
        end
        def run(flag)
          #{body}
        end
      end
    RUBY
    model.trace(ID, **opts).last
  end

  def test_timing
    source = "@item = Item.new; @item.price(notify)"
    assert_equal ["::Item"], flow(source).first
    assert_equal ["::Item", "nil"], flow("@item = Item.new; notify; @item.price").first
    assert_equal ["::Item"], flow("@item = Item.new; notify; @item.price", stable: :other).first
    assert_equal ["::Item", "nil"], flow("@item = Item.new; @item.tick; @item.price", stable: :other).first
    assert_equal ["::Item"], flow("@item = Item.new; @item.tick; @item.price", stable: :same).first
    assert_equal ["nil"], flow("@item = Item.new; @item = nil; @item.price", stable: true).first
  end

  def test_paths
    prefix = "if flag || !@item; @item = Item.new; Random.hex; end; "
    assert_equal ["::Item"], flow(prefix + "@item.price", stable: true, constants: true).first
    assert_equal ["::Item", "nil"], flow(prefix + "@item.price", stable: true).first.sort
    assert_equal ["::Item"], flow("return if @item.nil?; @item.price; @item = Item.new").first
    assert_equal ["::Item"], flow("@item && @item.price; @item = Item.new").first
    assert_equal ["::Item", "nil"], flow("@item.price if flag; @item = Item.new").first.sort
  end

  def test_opaque_and_block
    f, _, seen = flow("@item = Item.new; run_block { @item.price }", stable: true)
    refute seen
    assert_includes f, "nil"
    assert_includes flow("@item = Item.new; @item = external; @item.price", stable: true).first, "nil"
  end
end
