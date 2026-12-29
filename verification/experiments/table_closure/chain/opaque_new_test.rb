# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_new"

class OpaqueNewTest < Minitest::Test
  def test_ancestor_shadow_and_override
    own = {}
    modules = {"Shop"=>{"objects"=>%w[Shop Base Object]},
               "Cart"=>{"class"=>true,"itself"=>%w[<Cart> Class],"own"=>own},
               "Class"=>{"methods"=>{"new"=>0}}}
    table = {"modules"=>modules,"constants"=>%w[Cart],"others"=>[],"later"=>["Base::Cart"]}
    index = Chain::OpaqueNew.new(table)
    classify = lambda do |text|
      index.classify(Prism.parse(text).value.statements.body.first,["::Shop",false,"buy"])
    end
    assert_equal :shadow, classify.call("Cart.new")
    assert_equal :class_native, classify.call("::Cart.new")
    own["new"] = 0
    assert_equal :opaque, classify.call("::Cart.new")
    own["new"] = nil
    assert_equal :undefined, classify.call("::Cart.new")
    own["new"] = ["/gems/shop.rb",1,"new"]
    assert_equal :gem, classify.call("::Cart.new")
  end
end
