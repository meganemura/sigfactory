# A controller that writes the key before a method of its concern reads it.
SHOP = {
  "write" => {
    "app/controllers/writtens_controller.rb" => <<~'RUBY',
      class WrittensController < ActionController::Base
        include WrittenReads

        def show
          params[:box_id] = 1
          @seen = read_written
        end
      end
    RUBY
    "app/controllers/concerns/written_reads.rb" => <<~'RUBY',
      module WrittenReads
        private

        def read_written = params[:box_id]
      end
    RUBY
    "config/routes.rb" => <<~'RUBY'
      Rails.application.routes.draw do
        get "/writtens/:box_id", to: "writtens#show"
      end
    RUBY
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze

CASES = [
  ["the controller writes the key first", nil, "1", "WrittenReads#read_written"]
].freeze
