# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_text.rb" => <<~SRC
    class ParcelText
      class Answer
        def ! = 42
      end
      def changed
        text = String.new("box")
        def text.include?(*) = Answer.new
        text.exclude?("x")
      end
      def control = "box"
    end
  SRC
} }.freeze
CASES = [
  ["nonboolean negation", nil, "42", "ParcelText#changed"],
  ["control", nil, '"box"', "ParcelText#control"]
].freeze
