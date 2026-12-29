# frozen_string_literal: true

require "minitest/autorun"
require_relative "signed_inputs"

class SignedInputsTest < Minitest::Test
  def test_qualification_and_overloads
    index = Chain::SignedInputs.new
    index.read(RBS::Parser.parse_signature(<<~RBS).last)
      module Shop
        class Cart
          def self.find: (String) -> Cart
                       | (Array[String]) -> Array[Cart]
          def price: () -> Integer?
          def unknown: () -> Array[untyped]
          def other: () -> String
                   | (Integer) -> untyped
        end
      end
    RBS
    assert index.signed?(["::Shop::Cart", true, "find"])
    refute index.signed?(["::Shop::Cart", false, "find"])
    assert index.signed?(["::Shop::Cart", false, "price"])
    refute index.signed?(["::Shop::Cart", false, "unknown"])
    refute index.signed?(["::Shop::Cart", false, "other"])
  end
end
