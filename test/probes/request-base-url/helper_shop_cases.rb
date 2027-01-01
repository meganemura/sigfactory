# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    module Rack::Request::Helpers
      def base_url = 12
    end

    class LinksController < ActionController::Base
      def origin = request.base_url
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["helper override", nil, "12", "LinksController#origin"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
