SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"depots\", to: \"depots#index\"\nend\n",
    "app/controllers/depots_controller.rb" => <<~RUBY
      class DepotsController < ActionController::Base
        attr_accessor :_request

        def index
          original = request
          begin
            self._request = 7
            value = read_request
          ensure
            self._request = original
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
  ["attr_accessor on the backing field gives another request", nil, "7", "DepotsController#read_request"]
].freeze
