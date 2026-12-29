# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_origins"

class FieldOriginsTest < Minitest::Test
  ID = "v:::Shop@item"

  def shop(value, locals: false, name: "shop_price")
    src = <<~RUBY
      class Shop
        def set(flag)
          @item = nil
          #{value}
        end
        def price
          @item.#{name}
        end
      end
    RUBY
    model = FieldOrigins.new(src, locals: locals)
    model.align(FieldOrigins.new(src))
    model
  end

  def test_one_sided_rejection
    model = shop("@item = Product.new")
    f, r, both = model.nil_check(ID, :ordinary)
    assert_equal ["::Product", "nil"], f
    assert_operator r.size, :>, 1
    assert_equal ["::Product"], both
    assert_empty model.query(ID, :ordinary).last
    assert_equal both, model.nil_check(ID, :ordinary, unknown: true).last
    assert_equal f, model.nil_check(ID, :ordinary, dynamic_nil: true).last
    assert_operator model.nil_check(ID, :literal).last.size, :>, 1
    assert_equal f, shop("@item = Product.new", name: "nil?").nil_check(ID, :ordinary).last
  end

  def test_locals_and_hidden_choices
    src = "x = Product.new\n@item = x"
    assert_operator shop(src).nil_check(ID, :ordinary).last.size, :>, 1
    assert_equal ["::Product"], shop(src, locals: true).nil_check(ID, :ordinary).last
    ["x = Product.new if flag\n@item = x", "@item = Product.new\n@item = unknown",
     "@item = Product.new\n@item = Alternate.new"].each do |body|
      assert_operator shop(body, locals: true).nil_check(ID, :ordinary).last.size, :>, 1
    end
  end
end
