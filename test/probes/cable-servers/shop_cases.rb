# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_cable.rb" => <<~SRC
    class ParcelCable
      def first = ActionCable.server
      def again = ActionCable.server { :ignored }
    end
  SRC
} }.freeze
SERVER = "Instance[%w[ActionCable::Server::Base ActionCable::Server::Connections ActionCable::Server::Broadcasting Object ActiveSupport::Tryable Kernel BasicObject]]"
CASES = [
  ["first", nil, SERVER, "ParcelCable#first"],
  ["block", nil, SERVER, "ParcelCable#again"]
].freeze
