# frozen_string_literal: true

require "minitest/autorun"
require_relative "block_forwarding"

class BlockForwardingTest < Minitest::Test
  def test_tail
    {"yield"=>:direct,"yield; self"=>:yield_present,"return 1 if stop; yield"=>:yield_present,
     "self"=>:self,"other"=>:other}.each do |text,expected|
      body = Prism.parse("def wrap; #{text}; end").value.statements.body.first.body
      assert_equal expected, Chain::BlockForwarding.shape(body)
    end
  end
end
