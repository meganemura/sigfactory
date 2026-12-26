# Code that runs late puts a concern of the controllers on an object of its own.
SHOP = {
  "write" => {
    "app/controllers/lents_controller.rb" => <<~'RUBY',
      class LentsController < ActionController::Base
        include LentReads

        def show
          @seen = read_lent
        end
      end
    RUBY
    "app/models/lent_box.rb" => <<~'RUBY',
      class LentBox
        def params = {}

        def seen = extend(LentReads).send(:read_lent)
      end
    RUBY
    "app/controllers/concerns/lent_reads.rb" => <<~'RUBY',
      module LentReads
        private

        def read_lent = params[:box_id]
      end
    RUBY
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        get "/lents/:box_id", to: "lents#show"
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["code extends an object with the concern", nil, "nil", "LentReads#read_lent"]
].freeze
