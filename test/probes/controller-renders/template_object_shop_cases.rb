# frozen_string_literal: true

# TemplateRenderer accepts the object itself when it answers render.
# A String subclass can do that too. Keep a plain render as a control.
SHOP = { "write" => {
  "app/views/cards/show.html.erb" => "parcel",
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
      def named = render(template: "cards/show", layout: false)
      def default_layout = render(template: "cards/show")
      def ordinary = render(plain: "parcel")
    end
  SRC
} }.freeze
CASES = [
  ["custom template body", nil, '["parcel"]', "ParcelsController#custom"],
  ["literal template path", nil, '"parcel"', "ParcelsController#named"],
  ["literal with default layout", nil, '"parcel"', "ParcelsController#default_layout"],
  ["plain body", nil, '"parcel"', "ParcelsController#ordinary"]
].freeze
