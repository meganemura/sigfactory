# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_join"

class FieldJoinTest < Minitest::Test
  ID = "v:::Shop@item"

  def shop(test: "flag || !@item", suffix: "", alt: "")
    FieldJoin.new(<<~RUBY)
      class Shop
        def price(flag)
          if #{test}
            @item = nil
            @item = Product.new
            #{suffix}
          #{alt}
          end
          amount = @item.shop_price
        end
      end
    RUBY
  end

  def test_read_is_not_whole_field
    model = shop(suffix: "notify")
    prior = model.project(ID, :prior)
    assert_equal 2, prior.length
    assert_equal ["::Product", "nil"], prior.first[1]
    assert_equal ["::Product"], prior.last[1]
    %i[prior no_guard no_order barrier].each do |mode|
      assert_equal ["::Product", "nil"], model.project(ID, mode).last.first
    end
    assert_equal ["::Product"], model.project(ID, :stable).last.first
    assert_equal ["::Product"], model.project(ID, :stable, unknown: true).last.first
    assert_equal ["::Product", "nil"], model.project(ID, :barrier, dynamic_nil: true).last[1]
    assert_equal ["::Product"], shop.project(ID, :barrier).last.first
  end

  def test_unrecognized_or_overwritten
    [shop(test: "!@item && flag"), shop(test: "!@other"),
     shop(alt: "else; @item = nil"), shop(suffix: "@item = nil")].each do |model|
      assert_nil model.project(ID, :stable).last.last
      assert_includes model.project(ID, :stable).last.first, "nil"
    end
  end

  def test_enumerated_normal_paths
    # Abstract notify either preserves the fresh product or clears the field.
    model = shop(suffix: "notify")
    [:stable, :barrier].each do |mode|
      values = [true, false].product(["nil", "::Product"]).flat_map do |flag, before|
        if flag || before == "nil"
          mode == :stable ? ["::Product"] : ["::Product", "nil"]
        else
          [before]
        end
      end
      assert_equal values.uniq.sort, model.project(ID, mode).last.first.sort
    end
  end
end
