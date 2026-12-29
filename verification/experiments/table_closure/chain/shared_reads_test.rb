# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_reads"

class SharedReadsTest < Minitest::Test
  def test_reassignment_and_scope
    {"x.a; x.b"=>:stable,"x.a; x = other; x.b"=>:write,
     "x.a; each { x.b }"=>:scope,"x.a; x.a"=>:one_name,
     "x = item; x.a; x.b"=>:stable,"item.a; item.b"=>:send}.each do |body,expected|
      node = Prism.parse("def read(x); #{body}; end").value.statements.body.first
      call,state = Chain::SharedReads.index(node).find { |n,_| n.name == :a }
      assert call
      assert_equal expected,state
    end
  end
end
