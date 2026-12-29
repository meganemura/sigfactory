# frozen_string_literal: true

require "minitest/autorun"
require_relative "paired_bodies"

class PairedBodiesTest < Minitest::Test
  def test_other_write_visible_even_when_memo_constructs
    tree = Prism.parse("def item; @item ||= begin; Item.new; end; end; def reset; @item = nil; end").value
    tail = tree.statements.body.first.body.body.last
    assert_equal [:new,true],Chain::PairedBodies.memo_shape(tail,tree)
    assert_equal [:new,false],Chain::PairedBodies.memo_shape(tail,tree.statements.body.first)
  end

  def test_early_return_prevents_tail_classification
    {"@item ||= Item.new"=>:instance_variable_or_write_node,
     "return nil if empty?; Item.new"=>:explicit,"Item.new"=>:constructor}.each do |body,expected|
      node = Prism.parse("def item; #{body}; end").value.statements.body.first
      assert_equal expected,Chain::PairedBodies.shape(node)
    end
  end
end
