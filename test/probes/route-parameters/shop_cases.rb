# RouteParameters types params[:id] as ::String when every route reaching the
# controller gives :id as a required path segment and RouteReach sees no write
# on params. These cases bypass that check at run time in Action Pack 8.1:
# - p4: writing request.env["action_dispatch.request.path_parameters"][:id]
# - p5: aliasing request.path_parameters into a local and writing pp[:id]
# - p3: calling a controller action directly with non-String path_parameters
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/boxes_controller.rb" => <<~RUBY,
      class BoxesController < ActionController::Base
        def show
          params[:id]
        end

        def env_write
          request.env["action_dispatch.request.path_parameters"][:id] = 1
          params[:id]
        end

        def alias_write
          pp = request.path_parameters
          pp[:id] = 1
          params[:id]
        end
      end
    RUBY
    "config/routes.rb" => <<~RUBY
      Rails.application.routes.draw do
        get "/boxes/:id", to: "boxes#show"
        get "/boxes/:id/env_write", to: "boxes#env_write"
        get "/boxes/:id/alias_write", to: "boxes#alias_write"
      end
    RUBY
  }
}.freeze
CASES = [
  ["p3 action called with non-String path_parameters", nil, "1", "BoxesController#show"],
  ["p4 request.env path_parameters write", nil, "1", "BoxesController#env_write"],
  ["p5 local alias of request.path_parameters write", nil, "1", "BoxesController#alias_write"]
].freeze
