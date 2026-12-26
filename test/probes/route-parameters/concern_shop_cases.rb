# Reads of a route's key in a module that controllers include: such a read is
# a String only where every route of every class that holds the module gives
# the key, and nothing but controllers holds it.
SHOP = {
  "write" => {
    "app/controllers/rights_controller.rb" => <<~'RUBY',
      class RightsController < ActionController::Base
        include RightReads

        def show
          @seen = read_right
        end
      end
    RUBY
    "app/controllers/firsts_controller.rb" => <<~'RUBY',
      class FirstsController < ActionController::Base
        include SomeReads

        def show
          @seen = read_some
        end
      end
    RUBY
    "app/controllers/seconds_controller.rb" => <<~'RUBY',
      class SecondsController < ActionController::Base
        include SomeReads

        def show
          @seen = read_some
        end
      end
    RUBY
    "app/controllers/vieweds_controller.rb" => <<~'RUBY',
      class ViewedsController < ActionController::Base
        include ViewedReads

        def show
          @seen = read_viewed
        end
        helper_method :read_viewed
      end
    RUBY
    "app/controllers/serveds_controller.rb" => <<~'RUBY',
      class ServedsController < ActionController::Base
        include ServedReads

        def show
          @seen = read_served
        end
      end
    RUBY
    "app/models/served_box.rb" => <<~'RUBY',
      class ServedBox
        include ServedReads

        def method_missing(_name) = {}

        def seen = read_served
      end
    RUBY
    "app/controllers/routeds_controller.rb" => <<~'RUBY',
      class RoutedsController < ActionController::Base
        include UnroutedReads

        def show
          @seen = read_unrouted
        end
      end
    RUBY
    "app/controllers/unrouteds_controller.rb" => <<~'RUBY',
      class UnroutedsController < ActionController::Base
        include UnroutedReads

        def show
          @seen = read_unrouted
        end
      end
    RUBY
    "app/controllers/baseds_controller.rb" => <<~'RUBY',
      class BasedsController < ActionController::Base
        include BasedReads
      end
    RUBY
    "app/controllers/kinds_controller.rb" => <<~'RUBY',
      class KindsController < BasedsController
        def show
          @seen = read_based
        end
      end
    RUBY
    "app/controllers/others_controller.rb" => <<~'RUBY',
      class OthersController < BasedsController
        def show
          @seen = read_based
        end
      end
    RUBY
    "app/controllers/concerns/right_reads.rb" => <<~'RUBY',
      module RightReads
        private

        def read_right = params[:box_id]
      end
    RUBY
    "app/controllers/concerns/some_reads.rb" => <<~'RUBY',
      module SomeReads
        private

        def read_some = params[:box_id]
      end
    RUBY
    "app/controllers/concerns/viewed_reads.rb" => <<~'RUBY',
      module ViewedReads
        private

        def read_viewed = params[:box_id]
      end
    RUBY
    "app/controllers/concerns/served_reads.rb" => <<~'RUBY',
      module ServedReads
        private

        def read_served = params[:box_id]
      end
    RUBY
    "app/controllers/concerns/unrouted_reads.rb" => <<~'RUBY',
      module UnroutedReads
        private

        def read_unrouted = params[:box_id]
      end
    RUBY
    "app/controllers/concerns/based_reads.rb" => <<~'RUBY',
      module BasedReads
        private

        def read_based = params[:box_id]
      end
    RUBY
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        get "/rights/:box_id", to: "rights#show"
        get "/firsts/:box_id", to: "firsts#show"
        get "/seconds", to: "seconds#show"
        get "/vieweds/:box_id", to: "vieweds#show"
        get "/serveds/:box_id", to: "serveds#show"
        get "/routeds/:box_id", to: "routeds#show"
        get "/kinds/:box_id", to: "kinds#show"
        get "/others", to: "others#show"
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["a concern whose controllers all get the key from the route (right)", nil, "'1'", "RightReads#read_right"],
  ["one of two controllers has a route without the key", nil, "nil", "SomeReads#read_some"],
  ["a view may run the method of the concern", nil, "nil", "ViewedReads#read_viewed"],
  ["a class that is no controller includes the concern", nil, "nil", "ServedReads#read_served"],
  ["a controller that no route names includes the concern", nil, "nil", "UnroutedReads#read_unrouted"],
  ["a subclass of the controller has a route without the key", nil, "nil", "BasedReads#read_based"]
].freeze
