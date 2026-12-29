# frozen_string_literal: true

# Same words as the Rails macros, different receivers at run time.
SHOP = {
  "write" => {
    "app/controllers/cards_controller.rb" => <<~RUBY,
      class CardsController < ActionController::Base
        def self.default(from:) = from.call
        def sender = "x"
        def self.check_from
          default from: -> { sender }
        end
      end
    RUBY
    "app/models/leaflet.rb" => <<~RUBY
      class Leaflet
        def self.helper = yield
        helper do
          def link = link_to("home", "/")
        end
        def title = "home"
      end
    RUBY
  }
}.freeze
CASES = [
  ["The instance answers sender", "CardsController.new.sender", '"x"', "CardsController#sender"],
  ["The ordinary class answers title", "Leaflet.new.title", '"home"', "Leaflet#title"]
].freeze
