# frozen_string_literal: true

# The control of helper_shop_cases: a helper that writes no buffer keeps
# the String of a render.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/views/pages/show.html.erb" => "<%= shout(\"x\") %>",
  "app/helpers/shout_helper.rb" => "module ShoutHelper\n  def shout(text) = text.upcase\nend\n",
  "app/controllers/pages_controller.rb" => <<~SRC
    class PagesController < ActionController::Base
      def show = render(template: "pages/show", layout: false)
    end
  SRC
} }.freeze
CASES = [["control plain helper", nil, '"X"', "PagesController#show"]].freeze
