# frozen_string_literal: true

require "minitest/autorun"
require_relative "boolean_exits"

class BooleanExitsTest < Minitest::Test
  def test_keep_non_boolean_alternatives
    {"x.ready?"=>:candidate,"x =~ /a/"=>:match_index,"return nil if x; y.ready?"=>:nil,
     "x ? y.ready? : 1"=>:literal,"x.ready? && other"=>:unknown}.each do |body,kind|
      node = Prism.parse("def check(x); #{body}; end").value.statements.body.first
      assert_equal kind,Chain::BooleanExits.screen(node)
    end
  end
end
