# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_index.rb" => <<~SRC
    class ParcelIndex
      def by_text = [1, 2].index_by { |n| n.to_s }
      def by_size = %w[red tan].index_by(&:length)
      def keys = [1, 2].index_by(&:to_s).keys
      def values = [1, 2].index_by(&:to_s).values
      def plain = [1, 2].index_by
      def explicit_nil = [1, 2].index_by(&nil)
      def stopped = [1, 2].index_by { break :stopped }
      def control = "parcel"
    end
  SRC
} }.freeze
CASES = [
  ["key block", nil, '{"1" => 1, "2" => 2}', "ParcelIndex#by_text"],
  ["duplicate key", nil, '{3 => "tan"}', "ParcelIndex#by_size"],
  ["keys", nil, '%w[1 2]', "ParcelIndex#keys"],
  ["values", nil, '[1, 2]', "ParcelIndex#values"],
  ["no block", nil, '[1, 2].each', "ParcelIndex#plain"],
  ["nil block", nil, '[1, 2].each', "ParcelIndex#explicit_nil"],
  ["break", nil, ':stopped', "ParcelIndex#stopped"],
  ["control", nil, '"parcel"', "ParcelIndex#control"]
].freeze
