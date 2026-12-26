# frozen_string_literal: true
# The same methods of a library, given another body while the app runs.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/cards_controller.rb" => <<~CONTROLLER, "app/models/sieve.rb" => <<~MODEL, "app/models/signpost.rb" => <<~POST } }.freeze
  class CardsController < ActionController::Base
    def combined_fragment_cache_key(key) = super
  end
CONTROLLER
  class Sieve < Rails::HTML::PermitScrubber
    def scrub(node) = super

    def scrub_attribute?(name) = super
  end
MODEL
  class Signpost
    def self.move
      AbstractController::Caching::Fragments.define_method(:combined_fragment_cache_key) { |_key| 5 }
      Rails::HTML::PermitScrubber.prepend(Module.new { def scrub_attribute?(_name) = 5 })
      Rails::HTML::PermitScrubber.class_eval { def scrub(_node) = BasicObject.new }
    end
  end
POST
CASES = [
  ["LV super key replaced", nil, "5", "CardsController#combined_fragment_cache_key"],
  ["LV super attribute replaced", nil, "5", "Sieve#scrub_attribute?"],
  ["LV super scrub replaced", nil, "BasicObject.new", "Sieve#scrub"]
].freeze
