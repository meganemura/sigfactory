# frozen_string_literal: true
# A class method that gives the module of a controller's helpers another
# method once the app runs: `helpers` keeps no type.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/helpers/cards_helper.rb" => "module CardsHelper\n  def badge = \"new\"\nend\n", "app/controllers/cards_controller.rb" => <<~CARDS } }.freeze
  class CardsController < ActionController::Base
    def self.louder = helper_method(:badge)

    def one = helpers.badge

    def badge = 5
  end
CARDS
CASES = [["LV helpers late macro", nil, "5", "CardsController#one"]].freeze
