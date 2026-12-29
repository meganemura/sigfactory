# frozen_string_literal: true

require "minitest/autorun"
require_relative "view_inventory"

class ViewInventoryTest < Minitest::Test
  def test_same_method_different_owners
    text = <<~RBS
      interface ::Shop::_View
        def title: () -> ::String
      end
      interface ::Shop::_Record
        def title: () -> ::String
      end
      interface ::Sale::_View
        def title: () -> ::String
      end
    RBS
    assert_equal ["m:::Shop::_View#title", "m:::Sale::_View#title"], ViewInventory.interfaces(text)
    assert_empty ViewInventory.interfaces("class Shop\nend")
  end
end
