# frozen_string_literal: true

require "minitest/autorun"
require_relative "multiple_delegates"

class MultipleDelegatesTest < Minitest::Test
  def test_options
    {"delegate :price, to: :shop"=>:reader,"delegate :price, to: :@shop"=>:field,
     "delegate :price, to: :shop, allow_nil: true"=>:nullable,
     "delegate :cost, to: :shop"=>:not_listed,"delegate :price, to: :shop, prefix: true"=>:prefix}.each do |text,kind|
      assert_equal kind,Chain::MultipleDelegates.analyze(Prism.parse(text).value.statements.body.first,"price")
    end
  end
end
