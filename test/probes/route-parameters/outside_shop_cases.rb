# frozen_string_literal: true

# An object of the app that holds the controller reads its params in every
# action, so a key that `index` does not have may be nil there. The class
# of params is one for a controller, so the key loses its type in all of
# them, which is why this stands in a shop of its own.
SHOP = {
  "write" => {
    "app/models/picked_row.rb" => <<~RUBY,
      class PickedRow
        def initialize(controller)
          @controller = controller
        end

        def key = @controller.params[:id]
      end
    RUBY
    "app/controllers/picks_controller.rb" => <<~RUBY,
      class PicksController < ActionController::Base
        def index
          PickedRow.new(self).key
          head :ok
        end

        def show
          own
          head :ok
        end

        private

        def own = params[:id]
      end
    RUBY
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :picks, only: %i[index show]\nend\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [["params read by an object that holds the controller", nil, "nil", "PickedRow#key"]].freeze
