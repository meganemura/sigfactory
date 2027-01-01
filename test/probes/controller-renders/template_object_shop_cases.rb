# frozen_string_literal: true

# TemplateRenderer accepts the object itself when it answers render.
# A String subclass can do that too. Keep a plain render as a control.
SHOP = { "write" => {
  "app/models/parcel_template.rb" => <<~SRC,
    class ParcelTemplate < String
      def format = :html
      def identifier = "parcel"
      def render(*) = ["parcel"]
    end
  SRC
  "app/controllers/parcels_controller.rb" => <<~SRC
    class ParcelsController < ActionController::Base
      def custom = render(template: ParcelTemplate.new, layout: false)
      def ordinary = render(plain: "parcel")
    end
  SRC
} }.freeze
CASES = [
  ["custom template body", nil, '["parcel"]', "ParcelsController#custom"],
  ["plain body", nil, '"parcel"', "ParcelsController#ordinary"]
].freeze
