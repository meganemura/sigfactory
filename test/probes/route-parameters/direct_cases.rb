# RouteParameters types params[:id] as ::String when every route reaching the
# controller gives :id as a required path segment. Code of the application
# that runs an action itself, with an env of its own, bypasses the router, and
# its path parameters may hold any value (Action Pack 8.1):
# - p3: BoxesController.action(:show).call(env) with { id: 1 }
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/boxes_controller.rb" => <<~RUBY,
      class BoxesController < ActionController::Base
        def show
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "app/models/box_relay.rb" => <<~RUBY,
      class BoxRelay
        def self.call(env)
          env["action_dispatch.request.path_parameters"] = { id: 1 }
          BoxesController.action(:show).call(env)
        end
      end
    RUBY
    "config/routes.rb" => <<~RUBY
      Rails.application.routes.draw do
        get "/boxes/:id", to: "boxes#show"
      end
    RUBY
  }
}.freeze
CASES = [
  ["p3 action called with non-String path_parameters", nil, "1", "BoxesController#read_id"]
].freeze
