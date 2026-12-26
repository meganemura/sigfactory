# A page reads what a before_action of its controller writes, and a library's
# class that has the last name of a class of the app renders the page with no
# callback before it. The app's class has a render of its own, which says
# nothing of the library's.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/b1_controller.rb" => "class B1Controller < ActionController::Base\n  before_action :set_zone\n  def show = nil\n\n  private\n\n  def set_zone\n    @zone = \"west\"\n  end\nend\n",
    "app/views/b1/show.html.erb" => "<p><%= @zone.inspect %></p>\n",
    "app/models/renderer.rb" => "class Renderer\n  def initialize(context) = @context = context\n\n  def render(name = nil, **) = \"label\"\nend\n",
    "app/models/zone_page.rb" => "class ZonePage\n  def page = ActionController::Renderer.new(B1Controller, {}, {}).render(:show, layout: false)\nend\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["a library's class of the same last name", nil, "nil", "Sigfactory::Views::B1Controller@zone"]
].freeze
