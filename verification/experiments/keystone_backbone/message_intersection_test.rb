# frozen_string_literal: true

require "minitest/autorun"
require_relative "message_intersection"

class MessageIntersectionTest < Minitest::Test
  SHOP = <<~RUBY
    class A
      def initialize; end
      def shop_price; 1; end
    end
    class B
      def initialize; end
    end
    class C
      def shop_price; 2; end
    end
    class Shop
      def set(flag)
        @item = if flag then A.new else B.new end
      end
      def price
        @item.shop_price
      end
    end
  RUBY

  def test_joint_only_and_widening
    model = MessageIntersection.new(SHOP)
    id = "v:::Shop@item"
    f, r, both = model.compare(id, open_lookup: true)
    assert_equal %w[::A ::B], f.sort
    assert_equal %w[::A ::C], r.sort
    assert_equal ["::A"], both
    assert_equal both, model.compare(id, wide: true, unknown: true).last
    assert_equal f, model.compare(id, dynamic: true).last
    refute f.reject { |t| t == "::A" }.any? { |t| r.include?(t) }
    assert_equal f.sort, MessageIntersection.new(SHOP + "class B; def shop_price; 3; end; end").compare(id).last.sort
  end

  def test_dynamic_counterexamples
    ["def method_missing(name, *args); 3; end", "define_method(:shop_price) { 3 }"].each do |body|
      model = MessageIntersection.new(SHOP + "class B; #{body}; end")
      assert_equal ["::A"], model.compare("v:::Shop@item").last
      assert_equal %w[::A ::B], model.compare("v:::Shop@item", dynamic: true).last.sort
    end
  end
end
