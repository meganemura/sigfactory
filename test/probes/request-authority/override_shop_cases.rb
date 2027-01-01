# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    class ActionDispatch::Request
      def host_with_port = 12
    end

    class LinksController < ActionController::Base
      def authority = request.host_with_port
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["overridden authority", nil, "12", "LinksController#authority"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
