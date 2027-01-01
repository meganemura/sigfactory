# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_stub.rb" => <<~SRC
    require "active_support/testing/constant_stubbing"
    class ParcelStub
      include ActiveSupport::Testing::ConstantStubbing
      Price = 1
      def restore = stub_const(ParcelStub, :Price, 2) { "restored" }
      def remove = stub_const(ParcelStub, :Other, 3, exists: false) { 42 }
      def nothing = stub_const(ParcelStub, :Price, 2) { nil }
      def negative = stub_const(ParcelStub, :Price, 2) { false }
      def stopped = stub_const(ParcelStub, :Price, 2) { break :done }
    end
  SRC
} }.freeze
CASES = [
  ["existing", nil, '"restored"', "ParcelStub#restore"],
  ["absent", nil, "42", "ParcelStub#remove"],
  ["nil", nil, "nil", "ParcelStub#nothing"],
  ["false", nil, "false", "ParcelStub#negative"],
  ["break", nil, ":done", "ParcelStub#stopped"]
].freeze
