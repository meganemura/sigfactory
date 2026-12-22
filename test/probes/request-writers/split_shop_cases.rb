# The writer of request reached by a name in two literals.
# The action gives the request back.
# The values are what Action Pack 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :splits, only: :index\nend\n",
    "app/controllers/splits_controller.rb" => <<~RUBY
      class SplitsController < ActionController::Base
        def index
          original = request
          send("req" "uest=", 7)
          value = read_request
          send("req" "uest=", original)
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
  ["a send of a writer's name in two literals gives another request", nil, "7", "SplitsController#read_request"]
].freeze
