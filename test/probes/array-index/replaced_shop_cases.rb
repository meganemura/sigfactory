# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_index.rb" => <<~SRC
    class ParcelIndex
      def altered
        list = [1, 2]
        def list.block_given? = false
        list.index_by(&:to_s)
      end
      def control = "parcel"
    end
  SRC
} }.freeze
CASES = [
  ["hidden block", nil, "[1, 2].each", "ParcelIndex#altered"],
  ["control", nil, '"parcel"', "ParcelIndex#control"]
].freeze
