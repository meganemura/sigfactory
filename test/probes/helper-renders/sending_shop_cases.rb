# A send of a computed name in a view may reach any helper, so a helper
# whose render the text does not name and whose name no call writes still
# keeps the variables of the templates it may render untyped (U2).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/uncalled_render_helper.rb" => <<~RUBY,
      module UncalledRenderHelper
        def loud_render(*args)
          concat "render \#{args.inspect}"
          render(*args)
        end

        def quiet_render(*args)
          args[0] = "uncalled_pages/second"
          render(*args)
        end
      end
    RUBY
    "app/controllers/uncalled_pages_controller.rb" => <<~RUBY,
      class UncalledPagesController < ActionController::Base
        def first
          @tally = 1
        end

        def second
          @mark = 2
        end
      end
    RUBY
    "app/controllers/sending_pages_controller.rb" => <<~RUBY,
      class SendingPagesController < ActionController::Base
        def index
        end
      end
    RUBY
    "app/views/uncalled_pages/first.html.erb" => "<%= @tally %>\n",
    "app/views/uncalled_pages/second.html.erb" => "<%= @mark %>\n",
    "app/views/sending_pages/index.html.erb" => "<%= send([\"quiet\", \"render\"].join(\"_\"), \"sending_pages/part\") %>\n",
    "app/views/sending_pages/_part.html.erb" => "ok\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["U2 a helper reached by a computed send keeps it untyped", nil, "nil", "Sigfactory::Views::UncalledPagesController@mark"]
].freeze
