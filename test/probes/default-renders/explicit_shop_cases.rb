# The application layout runs around every page of every controller that
# inherits it. A before_action of ApplicationController writes the
# variable the layout reads, and a controller that skips that callback
# renders its page with the layout before any write, so the layout reads
# nil there (a bare `render` in the action, DR1).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/application_controller.rb" => <<~RUBY,
      class ApplicationController < ActionController::Base
        before_action :set_heading

        private

        def set_heading
          @heading = "Shop"
        end
      end
    RUBY
    "app/views/layouts/application.html.erb" => "<%= @heading %><%= yield %>\n",
    "app/controllers/pages_controller.rb" => <<~RUBY,
      class PagesController < ApplicationController
        skip_before_action :set_heading

        def show = render
      end
    RUBY
    "app/views/pages/show.html.erb" => "page\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["DR1 a controller that skips the callback renders the layout before the write", nil, "nil", "Sigfactory::Views::ApplicationController@heading"]
].freeze
