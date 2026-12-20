# Where every template under the controllers' view paths ends with its
# buffer, every render of the template options is typed a String. A view
# path that a controller prepends in a callback is read by no boot, and
# a template there may end with another value (CR7).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "themes/crates/early.html.erb" => "<% return 5 %>\n",
    "app/views/crates/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        before_action { prepend_view_path Rails.root.join("themes") }

        def early = render(:early, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR7 a view path prepended in a callback is read by no boot", nil, "5", "CratesController#early"]
].freeze
