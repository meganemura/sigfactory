# The render gates hold only where the app's own code names no method of
# ActionView::ViewPaths and sends no name it computes: a send of a
# computed name may prepend a view path as well as a call by its name, and
# a template there may end with another value (CR9).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "themes/crates/early.html.erb" => "<% return 5 %>\n",
    "app/views/crates/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        before_action { send(%w[prepend view path].join("_"), Rails.root.join("themes")) }

        def early = render(:early, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR9 a computed send prepends a view path in a callback", nil, "5", "CratesController#early"]
].freeze
