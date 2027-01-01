# frozen_string_literal: true

SHOP = { "write" => {
  "app/controllers/links_controller.rb" => <<~SRC
    module AlternateAuthority
      def host_with_port = 12
    end

    ActionDispatch::Request.prepend(AlternateAuthority)
    class LinksController < ActionController::Base
      def authority = request.host_with_port
      def ordinary = render(plain: "ok")
    end
  SRC
} }.freeze
CASES = [
  ["prepended override", nil, "12", "LinksController#authority"],
  ["control", nil, '"ok"', "LinksController#ordinary"]
].freeze
