# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_text.rb" => <<~SRC
    class ParcelText
      def absent = "box".exclude?("bag")
      def empty = "box".exclude?("")
      def ignored = "box".exclude?("b") { raise }
      def control = 42
    end
  SRC
} }.freeze
CASES = [
  ["absent", nil, "true", "ParcelText#absent"],
  ["empty", nil, "false", "ParcelText#empty"],
  ["ignored", nil, "false", "ParcelText#ignored"],
  ["control", nil, "42", "ParcelText#control"]
].freeze
