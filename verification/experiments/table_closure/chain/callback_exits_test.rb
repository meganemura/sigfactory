# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_exits"

class CallbackExitsTest < Minitest::Test
  def test_nested_exit
    ["break 2","next","raise","throw :done","return 3","price rescue nil"].each do |tail|
      call = Prism.parse("respond_to { |f| f.html { #{tail} } }").value.statements.body.first
      assert Chain::CallbackExits.control?(call),tail
    end
    refute Chain::CallbackExits.control?(Prism.parse("respond_to { |f| f.html }").value.statements.body.first)
  end
end
