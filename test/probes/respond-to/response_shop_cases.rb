# frozen_string_literal: true
# An initializer puts a module ahead of the collector that answers with another response.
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
  "config/initializers/collectors.rb" => <<~SRC
    module FixedResponse
      def response = -> { 5 }
    end
    ActionController::MimeResponds::Collector.prepend(FixedResponse)
  SRC
} }.freeze
CASES = [["response", nil, "5", "PlatesController#show"]].freeze
