# frozen_string_literal: true

# Inspecting the request header does not replace the flash.
SHOP = { "write" => {
  "app/controllers/parcels_controller.rb" => <<~SRC
    class ParcelsController < ActionController::Base
      def cached
        request.get_header(ActionDispatch::Flash::KEY)
        flash
      end

      def from_env
        request.env["action_dispatch.request.flash_hash"]
        flash
      end

      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
flash = "Instance[%w[ActionDispatch::Flash::FlashHash Enumerable ActiveSupport::Dependencies::RequireDependency Object ActiveSupport::ToJsonWithActiveSupportEncoder JSON::GeneratorMethods ActiveSupport::Tryable Kernel BasicObject]]"
CASES = [
  ["header read", nil, flash, "ParcelsController#cached"],
  ["env read", nil, flash, "ParcelsController#from_env"],
  ["plain body", nil, '"ok"', "ParcelsController#ordinary"]
].freeze
