# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    class LinksController < ActionController::Base
      def origin = request.base_url
      def ignored = request.base_url { 42 }
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["origin", nil, '"https://example.org"', "LinksController#origin"],
  ["ignored block", nil, '"https://example.org"', "LinksController#ignored"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
