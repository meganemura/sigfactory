# A _prefixes of the instance's own looks a template name up under other
# folders than the class gives at boot, so a controller that defines one
# gets no render of its own (CR3). notes/early.html.erb ends with 5.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/views/notes/early.html.erb" => "<% return 5 %>\n",
    "app/views/boxes/early.html.erb" => "<%= 1 %>\n",
    "app/controllers/boxes_controller.rb" => <<~RUBY
      class BoxesController < ActionController::Base
        def early = render(:early, layout: false)

        private

        def _prefixes = ["notes"]
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR3 an instance _prefixes of its own looks the name up elsewhere", nil, "5", "BoxesController#early"]
].freeze
