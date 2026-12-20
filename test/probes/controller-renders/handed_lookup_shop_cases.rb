# A send of a computed name with no argument after it calls no method of
# ActionView::ViewPaths that moves the lookup, but it may give the lookup
# context itself, which a later call moves: here a callback sends
# lookup_context by a computed name and prepends a view path on what it
# gets, so a template there may end with another value (CR10).
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "themes/crates/early.html.erb" => "<% return 5 %>\n",
    "app/views/crates/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        before_action { send(%w[lookup context].join("_")).prepend_view_paths([Rails.root.join("themes").to_s]) }

        def early = render(:early, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR10 a computed send hands on the lookup context, which a later call moves", nil, "5", "CratesController#early"]
].freeze
