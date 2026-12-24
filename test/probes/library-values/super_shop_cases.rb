# frozen_string_literal: true
# Methods of a booted app that give what a library's method gives to super.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/cards_controller.rb" => <<~CONTROLLER, "app/models/sieve.rb" => <<~MODEL, "app/models/desk.rb" => <<~DESK } }.freeze
  class CardsController < ActionController::Base
    def combined_fragment_cache_key(key) = super([request.host, key])
  end
CONTROLLER
  class Sieve < Rails::HTML::PermitScrubber
    def scrub(node) = super

    def scrub_attribute?(name) = super

    def keep_node?(node) = super
  end
MODEL
  class Desk
    def key = CardsController.new.tap { _1.request = ActionDispatch::TestRequest.create }.combined_fragment_cache_key("card")

    def lenient
      sieve = Sieve.new
      sieve.attributes = Class.new(Array) { def include?(_name) = 7 }.new
      sieve.scrub_attribute?("href")
    end

    def kept
      sieve = Sieve.new
      sieve.tags = Class.new(Array) { def include?(_name) = 7 }.new
      sieve.keep_node?(Struct.new(:name).new("b"))
    end
  end
DESK
CASES = [
  ["LV super key", nil, "[:views, \"test.host\", \"card\"]", "CardsController#combined_fragment_cache_key"],
  ["LV super key called", nil, "[:views, \"test.host\", \"card\"]", "Desk#key"],
  ["LV super scrub", nil, "Object.new", "Sieve#scrub"],
  ["LV super attribute", nil, "false", "Sieve#scrub_attribute?"],
  ["LV super attribute lenient", nil, "false", "Desk#lenient"],
  ["LV super keep", nil, "7", "Desk#kept"]
].freeze
