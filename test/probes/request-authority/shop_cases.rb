# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    class LinksController < ActionController::Base
      def authority = request.host_with_port
      def ignored = request.host_with_port { 42 }
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["authority", nil, '"example.org"', "LinksController#authority"],
  ["ignored block", nil, '"example.org"', "LinksController#ignored"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
