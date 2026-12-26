# frozen_string_literal: true
# A control: a class no controller inherits from defines the names.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC,
    class PlatesController < ActionController::Base

      def show
        respond_to do |format|
          format.html { "text" }
        end
      end
    end
  SRC
  "app/models/plain_thing.rb" => <<~SRC
    class PlainThing
      def respond_to(*) = 5
      def html = 5
    end
  SRC
} }.freeze
CASES = [["plain", nil, "\"text\"", "PlatesController#show"]].freeze
