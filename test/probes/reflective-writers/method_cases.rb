SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"depots\", to: \"depots#index\"\nend\n",
    "app/controllers/depots_controller.rb" => <<~RUBY
      class DepotsController < ActionController::Base
        def index
          original = request
          begin
            slot = :@_request
            method(:instance_variable_set).call(slot, 7)
            value = read_request
          ensure
            method(:instance_variable_set).call(slot, original)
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
  ["a bound writer gives another request", nil, "7", "DepotsController#read_request"]
].freeze
