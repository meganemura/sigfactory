# A controller's request is the ActionDispatch::Request the dispatch gave
# it, unless the app's code reaches the writer. Here an action gives the
# writer another name, sets 7 through it, and reads the request while it
# holds 7. The value is what Action Pack 8.1 gives at run time. The other
# ways to reach the writer are in test/outline_test.rb: one app holds one
# way, since each takes the type away everywhere.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  get \"depots\", to: \"depots#index\"\nend\n",
    "app/controllers/depots_controller.rb" => <<~RUBY
      class DepotsController < ActionController::Base
        alias swap request=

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
    RUBY
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["an alias of the writer gives another request", nil, "7", "DepotsController#read_request"]
].freeze
