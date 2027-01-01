# frozen_string_literal: true

SHOP = { "write" => {
  "app/channels/parcel_channel.rb" => <<~SRC,
    class ParcelChannel < ActionCable::Channel::Base
      def refuse = reject
      def ignored = reject { :ignored }
    end
  SRC
  "app/channels/other_channel.rb" => <<~SRC
    class OtherChannel < ActionCable::Channel::Base
      def refuse = reject
      private
      def reject = 42
    end
  SRC
} }.freeze
CASES = [
  ["ordinary", nil, "true", "ParcelChannel#refuse"],
  ["ignored block", nil, "true", "ParcelChannel#ignored"],
  ["replacement", nil, "42", "OtherChannel#refuse"]
].freeze
