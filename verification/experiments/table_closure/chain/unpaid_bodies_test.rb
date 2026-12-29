# frozen_string_literal: true

require "minitest/autorun"
require_relative "unpaid_bodies"

class UnpaidBodiesTest < Minitest::Test
  def test_tail
    {"1"=>:literal,"return if done; 1"=>:control,"@x"=>:read,"price"=>:call}.each do |text,expected|
      body = Prism.parse("def total; #{text}; end").value.statements.body.first.body
      assert_equal expected, Chain::UnpaidBodies.kind(body)
    end
  end
end
