# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_clock.rb" => <<~SRC
    require "active_support/testing/time_helpers"
    class ParcelClock
      include ActiveSupport::Testing::TimeHelpers
      def label = travel_to(Time.now) { "ready" }
      def negative = travel_to(Time.now, with_usec: true) { false }
      def nothing = travel_to(Time.now) { nil }
      def stopped = travel_to(Time.now) { break :done }
      def moved
        travel_to(Time.now)
      ensure
        travel_back
      end
    end
  SRC
} }.freeze
CASES = [
  ["string", nil, '"ready"', "ParcelClock#label"],
  ["false", nil, "false", "ParcelClock#negative"],
  ["nil", nil, "nil", "ParcelClock#nothing"],
  ["break", nil, ":done", "ParcelClock#stopped"],
  ["without block", nil, "nil", "ParcelClock#moved"]
].freeze
