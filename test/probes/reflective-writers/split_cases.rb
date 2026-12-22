SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"depots\", to: \"depots#index\"\nend\n",
    "app/controllers/depots_controller.rb" => <<~RUBY
      class DepotsController < ActionController::Base
        alias_method(:write_slot, "instance_" "variable_set")

        def index
          original = request
          begin
            slot = :@_request
            write_slot(slot, 7)
            value = read_request
          ensure
            write_slot(slot, original)
          end
          head(value == 7 ? :accepted : :ok)
        end

        def read_request = request
      end
    RUBY
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["a split aliased writer gives another request", nil, "7", "DepotsController#read_request"]
].freeze
