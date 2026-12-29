# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_flow"

class ReceiverFlowTest < Minitest::Test
  def flow(messages,slot = nil)
    modules = { "Array" => { "objects" => ["Array"], "methods" => { "first" => ["array.rb",1,"first"] } } }
    Chain::ReceiverFlow.steps([slot,nil,:array_node,nil,messages.size - 1,messages],modules)
  end

  def test_chain_requires_every_receiver
    assert_equal :indexed,Chain::ReceiverFlow.status(flow(["first"]))
    assert_equal :finite,Chain::ReceiverFlow.status(flow(["other"]))
    assert_equal :unknown,Chain::ReceiverFlow.status(flow(["first","price"]))
    assert_equal :unknown,Chain::ReceiverFlow.status(flow(["first"],"external:input"))
    assert_equal :unknown,Chain::ReceiverFlow.status([[Set["Array",:unknown],Set[:unknown]]])
  end
end
