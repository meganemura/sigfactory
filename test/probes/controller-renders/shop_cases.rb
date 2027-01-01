# Action Controller's render is typed ::String for plain template options
# when Reflect::PlainTemplates.paths returns a row. PlainTemplates.ends_with_buffer?
# stops at :def, :defs, and :lambda without checking their bodies. A template
# that writes @output_buffer inside a lambda or a def passes the gate yet
# returns an Integer at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/views/pages/lam.html.erb" => "<% -> { @output_buffer = 123 }.call %>\n",
    "app/views/pages/defm.html.erb" => "<% def _x; @output_buffer = 123; end; _x %>\n",
    "app/controllers/pages_controller.rb" => <<~RUBY
      class PagesController < ActionController::Base
        def lam = render(template: "pages/lam", layout: false)
        def defm = render(template: "pages/defm", layout: false)
      end
    RUBY
  }
}.freeze
CASES = [
  ["CR1 lambda writes @output_buffer", nil, "123", "PagesController#lam"],
  ["CR2 def writes @output_buffer", nil, "123", "PagesController#defm"]
].freeze
