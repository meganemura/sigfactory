# A page reads what a before_action of its controller writes, and something
# runs the page with no callback before it: a render on the controller's
# class or on Action Controller's own, one of the renderer, and in a callback
# ahead of the write the calls that render the action's own page.
# [name, nil, run-time value, target]
HELD = ->(name, more = "") { "class #{name}Controller < ActionController::Base\n  before_action :set_zone\n#{more}  def show = nil\n\n  private\n\n  def set_zone\n    @zone = \"west\"\n  end\nend\n" }
GATED = ->(body) { "  prepend_before_action { #{body} }\n" }
PAGE = "<p><%= @zone.inspect %></p>\n"
SHOP = {
  "write" => {
    "app/controllers/a0_controller.rb" => HELD.("A0"),
    "app/controllers/a1_controller.rb" => HELD.("A1"),
    "app/controllers/a2_controller.rb" => HELD.("A2"),
    "app/controllers/a3_controller.rb" => HELD.("A3"),
    "app/controllers/a4_controller.rb" => HELD.("A4", GATED.("default_render")),
    "app/controllers/a5_controller.rb" => HELD.("A5", GATED.("render_to_string; self.response_body = nil")),
    **(0..5).to_h { |at| ["app/views/a#{at}/show.html.erb", PAGE] },
    "app/models/more.rb" => <<~RUBY
      class More
        def one = A1Controller.render(:show, layout: false)
        def two = ActionController::Base.render(template: "a2/show", layout: false)
        def three = A3Controller.renderer.new.render(:show, layout: false)
      end
    RUBY
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["control: only the action renders the page", nil, "\"west\"", "Sigfactory::Views::A0Controller@zone"],
  ["a render on the controller's class", nil, "nil", "Sigfactory::Views::A1Controller@zone"],
  ["a render on Action Controller's class by the full name", nil, "nil", "Sigfactory::Views::A2Controller@zone"],
  ["a render of the controller's renderer", nil, "nil", "Sigfactory::Views::A3Controller@zone"],
  ["default_render ahead of the write", nil, "nil", "Sigfactory::Views::A4Controller@zone"],
  ["render_to_string with no argument ahead of the write", nil, "nil", "Sigfactory::Views::A5Controller@zone"]
].freeze
