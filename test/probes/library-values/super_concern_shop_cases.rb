# frozen_string_literal: true
# A concern of the app that answers a library's method ahead of the library:
# the library's type is held back, for super and for a call alike.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/cached_cards.rb" => <<~CONCERN, "app/controllers/cards_controller.rb" => <<~CONTROLLER } }.freeze
  module CachedCards
    extend ActiveSupport::Concern

    def combined_fragment_cache_key(key) = super([request.host, key]).join("/")
  end
CONCERN
  class CardsController < ActionController::Base
    include CachedCards

    def one = combined_fragment_cache_key("a")
  end
CONTROLLER
CASES = [
  ["LV super concern", nil, "\"views/test.host/a\"", "CachedCards#combined_fragment_cache_key"],
  ["LV super concern called", nil, "\"views/test.host/a\"", "CardsController#one"]
].freeze
