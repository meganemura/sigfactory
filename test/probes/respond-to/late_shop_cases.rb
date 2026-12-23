# frozen_string_literal: true
# A callback puts a module ahead of the controller that answers respond_to.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/controllers/plates_controller.rb" => <<~SRC,
    class PlatesController < ActionController::Base
      before_action { self.class.prepend(LateAnswers) }
      def show
        respond_to do |format|
          format.html { "text" }
        end
      end
    end
  SRC
  "lib/late_answers.rb" => <<~SRC
    module LateAnswers
      def respond_to(*) = 5
    end
  SRC
} }.freeze
CASES = [["late", nil, "5", "PlatesController#show"]].freeze
