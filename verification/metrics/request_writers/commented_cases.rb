SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"depots\", to: \"depots#index\"\nend\n",
    "app/controllers/base_depot_controller.rb" => <<~'SRC',
      # request
      class BaseDepotController < ActionController::Base
        alias_method :swap, :"reque\x73t="
      end
    SRC
    "app/controllers/depots_controller.rb" => <<~'SRC'
      class DepotsController < BaseDepotController
        def index
          original = request
          begin
            swap(7)
            value = read_request
          ensure
            swap(original)
          end
          head(value == 7 ? :accepted : :ok)
        end
        def read_request = request
      end
    SRC
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [["commented inherited writer", nil, "7", "DepotsController#read_request"]].freeze
