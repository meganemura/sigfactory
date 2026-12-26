# frozen_string_literal: true
# A booted app with controllers: what a helper called on a controller's
# `helpers` gives, from another class, from the controller, and from one
# below it whose views answer a name with another method.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/application_controller.rb" => "class ApplicationController < ActionController::Base\nend\n",
                      "app/controllers/cards_controller.rb" => <<~CARDS, "app/controllers/loud_cards_controller.rb" => <<~LOUD, "app/controllers/plain_controller.rb" => <<~PLAIN, "app/helpers/badges_helper.rb" => <<~BADGES, "app/models/signpost.rb" => <<~RUBY } }.freeze
  class CardsController < ApplicationController
    def label = helpers.badge
  end
CARDS
  module Loud
    def badge = 5
  end

  class LoudCardsController < CardsController
    helper Loud
  end
LOUD
  class PlainController < ApplicationController
    def label = helpers.badge

    def held = helpers.controller.class.name

    def mark = helpers.mark

    def self.label = helpers.badge
  end
PLAIN
  module BadgesHelper
    def badge = "new"

    def mark = "m"
  end
BADGES
  class Signpost
    def plain = PlainController.helpers.badge
    def cards = CardsController.helpers.badge
    def mark = CardsController.helpers.mark
    def plain_mark = PlainController.helpers.mark
    def markup = PlainController.helpers.content_tag(:b, "x").bytesize
    def loud = LoudCardsController.helpers.badge
    def controller = PlainController.helpers.controller
    def request = PlainController.helpers.request
  end
RUBY
CASES = [
  ["LV view plain", nil, "\"new\"", "Signpost#plain"],
  ["LV view cards", nil, "\"new\"", "Signpost#cards"],
  ["LV view loud", nil, "5", "Signpost#loud"],
  ["LV view controller", nil, "nil", "Signpost#controller"],
  ["LV view request", nil, "nil", "Signpost#request"],
  ["LV view own", nil, "\"new\"", "PlainController#label"],
  ["LV view own controller", nil, "\"PlainController\"", "PlainController#held"],
  ["LV view own mark", nil, "\"m\"", "PlainController#mark"],
  ["LV view mark", nil, "\"m\"", "Signpost#mark"],
  ["LV view plain mark", nil, "\"m\"", "Signpost#plain_mark"],
  ["LV view markup", nil, "8", "Signpost#markup"],
  ["LV view own class", nil, "\"new\"", "PlainController.label"],
  ["LV view below", nil, "5", "CardsController#label"]
].freeze
