# A controller whose own params answers ahead of Rails' in its concern.
SHOP = {
  "write" => {
    "app/controllers/owns_controller.rb" => <<~'RUBY',
      class OwnsController < ActionController::Base
        include OwnReads

        def show
          @seen = read_own
        end

        def params = {}
      end
    RUBY
    "app/controllers/concerns/own_reads.rb" => <<~'RUBY',
      module OwnReads
        private

        def read_own = params[:box_id]
      end
    RUBY
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        get "/owns/:box_id", to: "owns#show"
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["the controller has a params of its own", nil, "nil", "OwnReads#read_own"]
].freeze
