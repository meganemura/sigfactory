# frozen_string_literal: true

require "minitest/autorun"
require_relative "reaching_locals"

class ReachingLocalsTest < Minitest::Test
  def test_join
    {"if ok; x=1; else; x=2; end"=>["1","2"],"x=1 if ok"=>["1",:unset],
     "x=1; x=2"=>["2"],"x=1; ok && (x=2)"=>["1","2"],
     "x=1; list.each { x=2 }"=>[:scope]}.each do |body,expected|
      node = Prism.parse("def item; #{body}; x; end").value.statements.body.first
      sources = Chain::ReachingLocals.sources(node,node.body.body.last)
      assert_equal expected.to_set,sources.map { |n| Symbol === n ? n : n.slice }.to_set
    end
  end
end
