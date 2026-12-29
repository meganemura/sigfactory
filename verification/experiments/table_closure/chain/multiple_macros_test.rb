# frozen_string_literal: true

require "minitest/autorun"
require_relative "multiple_macros"

class MultipleMacrosTest < Minitest::Test
  def test_source_line
    tree = Prism.parse("attr_reader :item\ndelegate :price, to: :item\n").value
    assert_equal :reader,Chain::MultipleMacros.classify(tree,1)
    assert_equal :delegate,Chain::MultipleMacros.classify(tree,2)
    assert_equal :no_call,Chain::MultipleMacros.classify(tree,3)
  end
end
