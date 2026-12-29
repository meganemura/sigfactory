# frozen_string_literal: true

require "minitest/autorun"
require_relative "allocation"

class AllocationTest < Minitest::Test
  def test_lookup_collision
    shop = Class.new
    entries = %i[new superclass].map do |original|
      shop.define_singleton_method(:new, Class.instance_method(original))
      method = shop.method(:new)
      assert_equal shop.singleton_class, method.owner
      assert_nil method.source_location
      [method.source_location || 0, method.original_name, shop.new.class]
    end
    assert_equal entries[0][0], entries[1][0]
    refute_equal entries[0][1], entries[1][1]
    assert_equal shop, entries[0][2]
    assert_equal Class, entries[1][2]
  end

  def test_inherited_fallback
    base = "ActiveRecord::Inheritance::ClassMethods"
    model = { "class" => true, "objects" => ["Shop", "ActiveRecord::Base"],
              "itself" => ["<Shop>", base], "own" => { "new" => 0 } }
    modules = { "Shop" => model, base => { "methods" => { "new" => [] } } }
    assert_equal :opaque_over_inherited, Chain::Allocation.kind("Shop", modules)
    model["own"].clear
    assert_equal :inherited, Chain::Allocation.kind("Shop", modules)
    model["own"]["new"] = nil
    assert_equal :other, Chain::Allocation.kind("Shop", modules)
    model["own"]["new"] = 0
    modules.delete(base)
    assert_equal :opaque, Chain::Allocation.kind("Shop", modules)
  end
end
