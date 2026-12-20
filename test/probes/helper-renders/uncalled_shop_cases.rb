# A helper whose render the text does not name runs only where something
# calls it. With no call of its name, no symbol or string that names it,
# and no send of a computed name, the render does not run, whatever the
# body does with its parameters first, so a view's variable keeps the type
# its controller writes (U1). A send of a computed name anywhere in the
# views may reach any helper, so it is kept apart (sending_shop_cases.rb).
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
    "app/views/uncalled_pages/first.html.erb" => "<%= @tally %>\n",
    "app/views/uncalled_pages/second.html.erb" => "<%= @mark %>\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["U1 a helper render nothing calls leaves the view's variable typed", nil, "1", "Sigfactory::Views::UncalledPagesController@tally"]
].freeze
