# RouteParameters types params[:id] as ::String when every route reaching the
# controller gives :id as a required path segment and RouteReach sees no write
# on params. These cases bypass that check at run time in Action Pack 8.1:
# - p4: writing request.env["action_dispatch.request.path_parameters"][:id]
# - p5: aliasing request.path_parameters into a local and writing pp[:id]
# - p6: aliasing params into a local and writing it
# - p7: writing through params.permit!, which returns params itself
# - p8: writing the path parameters through request.headers, which reads env
# p3, an action run outside the router, is in direct_cases.rb.
# Each write is in a controller of its own, so a case shows only its shape.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/env_boxes_controller.rb" => <<~RUBY,
      class EnvBoxesController < ActionController::Base
        def show
          request.env["action_dispatch.request.path_parameters"][:id] = 1
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "app/controllers/alias_boxes_controller.rb" => <<~RUBY,
      class AliasBoxesController < ActionController::Base
        def show
          pp = request.path_parameters
          pp[:id] = 1
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "app/controllers/kept_boxes_controller.rb" => <<~RUBY,
      class KeptBoxesController < ActionController::Base
        def show
          kept = params
          kept[:id] = 1
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "app/controllers/permitted_boxes_controller.rb" => <<~RUBY,
      class PermittedBoxesController < ActionController::Base
        def show
          params.permit![:id] = 1
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "app/controllers/header_boxes_controller.rb" => <<~RUBY,
      class HeaderBoxesController < ActionController::Base
        def show
          request.headers["action_dispatch.request.path_parameters"][:id] = 1
          @seen = read_id
        end

        private

        def read_id = params[:id]
      end
    RUBY
    "config/routes.rb" => <<~RUBY
      Rails.application.routes.draw do
        get "/env_boxes/:id", to: "env_boxes#show"
        get "/alias_boxes/:id", to: "alias_boxes#show"
        get "/kept_boxes/:id", to: "kept_boxes#show"
        get "/permitted_boxes/:id", to: "permitted_boxes#show"
        get "/header_boxes/:id", to: "header_boxes#show"
      end
    RUBY
  }
}.freeze
CASES = [
  ["p4 request.env path_parameters write", nil, "1", "EnvBoxesController#read_id"],
  ["p5 local alias of request.path_parameters write", nil, "1", "AliasBoxesController#read_id"],
  ["p6 local alias of params write", nil, "1", "KeptBoxesController#read_id"],
  ["p7 params.permit! write", nil, "1", "PermittedBoxesController#read_id"],
  ["p8 request.headers path_parameters write", nil, "1", "HeaderBoxesController#read_id"]
].freeze
