# frozen_string_literal: true

# A truthy request header reaches flash unchanged. The same request
# still supplies an ordinary session.
SHOP = { "write" => {
  "app/controllers/parcels_controller.rb" => <<~SRC
    class ParcelsController < ActionController::Base
      def replaced
        request.flash = {}
        flash
      end

      def stored
        request.env["action_dispatch.request.flash_hash"] = {}
        flash
      end

      def ordinary = session
    end
  SRC
} }.freeze
CASES = [
  ["request setter", nil, "{}", "ParcelsController#replaced"],
  ["header", nil, "{}", "ParcelsController#stored"],
  ["session", nil, nil, "ParcelsController#ordinary"]
].freeze
