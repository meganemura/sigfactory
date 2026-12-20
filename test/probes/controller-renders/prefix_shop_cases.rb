# A controller's own render takes a template only by the names of the
# files right under the prefixes its class gives at boot (_prefixes), and
# only where every file under those prefixes ends with its buffer. Action
# View looks the name up where the instance's lookup context says, which
# the instance can move after boot: a view path it prepends in a callback
# (CR4), and the lookup context's prefixes changed in place, which a
# partial reads (CR5). The app's own files are read for such calls at
# boot, and one anywhere takes away every controller's render, so a
# controller that does neither is untyped too (CR6). notes/early.html.erb
# ends with 5, so without those calls the whole app's gate would fail
# and each controller would be listed on its own. A _prefixes of the
# instance's own is apart (own_prefixes_shop_cases.rb): the member names
# it in calls:, so its def withholds every controller's render.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/views/notes/early.html.erb" => "<% return 5 %>\n",
    "app/views/themes/crates/early.html.erb" => "<% return 5 %>\n",
    "app/views/drawers/_early.html.erb" => "<%= 1 %>\n",
    "app/views/notes/_early.html.erb" => "<% return 5 %>\n",
    "app/views/crates/early.html.erb" => "<%= 1 %>\n",
    "app/views/shelves/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/crates_controller.rb" => <<~RUBY,
      class CratesController < ActionController::Base
        before_action { prepend_view_path Rails.root.join("app/views/themes") }

        def early = render(:early, layout: false)
      end
    RUBY
    "app/controllers/drawers_controller.rb" => <<~RUBY,
      class DrawersController < ActionController::Base
        def early
          lookup_context.prefixes.replace(["notes"])
          render(partial: "early")
        end
      end
    RUBY
    "app/controllers/shelves_controller.rb" => <<~RUBY
      class ShelvesController < ActionController::Base
        def early = render(:early, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR4 a view path prepended in a callback holds another file of the name", nil, "5", "CratesController#early"],
  ["CR5 the lookup context's prefixes changed in place", nil, "5", "DrawersController#early"],
  ["CR6 a controller that keeps its lookup context, in an app that moves another one", nil, '"1\n"', "ShelvesController#early"]
].freeze
