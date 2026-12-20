# PlainTemplates::MOVERS checks prepend_view_path, append_view_path,
# lookup_context, and @_lookup_context, but not view_paths= (a class method
# on ActionView::ViewPaths::ClassMethods). Replacing view_paths in a callback
# loads a template under themes/ that returns 5, while render is typed String.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "themes/crates/early.html.erb" => "<% return 5 %>\n",
    "app/views/crates/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/crates_controller.rb" => <<~RUBY
      class CratesController < ActionController::Base
        before_action { self.class.view_paths = [Rails.root.join("themes"), *view_paths] }

        def early = render(:early, layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR8 view_paths= in a callback bypasses MOVERS", nil, "5", "CratesController#early"]
].freeze
