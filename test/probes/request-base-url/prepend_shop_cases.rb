# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    module AlternateOrigin
      def base_url = 12
    end

    ActionDispatch::Request.prepend(AlternateOrigin)
    class LinksController < ActionController::Base
      def origin = request.base_url
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["prepended override", nil, "12", "LinksController#origin"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
