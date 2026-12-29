# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_yields"

class LocalYieldsTest < Minitest::Test
  def test_innermost_binding
    {"items.each { |x| rows.map { |x| x } }"=>[:map,:call_node,0],
     "items.each { |x| x=1; x }"=>[:write],
     "items.each { |a,x| x }"=>[:each,:call_node,1]}.each do |body,expected|
      node = Prism.parse("def get; #{body}; end").value.statements.body.first
      read = ResponseRoute.nodes(node).grep(Prism::LocalVariableReadNode).first
      assert_equal expected,Chain::LocalYields.producer(node,read)
    end
  end
end
