# frozen_string_literal: true

# The control of helper_shop_cases: a helper that writes no buffer keeps
# the String of a render, and so does a to_json that ends with JSON text.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/views/pages/show.html.erb" => "<%= shout(\"x\") %>",
  "app/helpers/shout_helper.rb" => "module ShoutHelper\n  def shout(text) = text.upcase\nend\n",
  "app/models/tally.rb" => "class Tally\n  def to_json(*args) = { a: 1 }.to_json(*args)\nend\n",
  "app/controllers/pages_controller.rb" => <<~SRC
    class PagesController < ActionController::Base
      def show = render(template: "pages/show", layout: false)
      def tally = render(json: Tally.new)
    end
  SRC
} }.freeze
CASES = [["control plain helper", nil, '"X"', "PagesController#show"],
         ["control to_json text", nil, '"{\"a\":1}"', "PagesController#tally"]].freeze
