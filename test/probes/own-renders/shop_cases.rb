# A page reads what a before_action of its controller writes, and code outside
# hands the controller on. A render that a class of the app writes runs no page.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/b0_controller.rb" => "class B0Controller < ActionController::Base\n  before_action :set_zone\n  def show = nil\n\n  private\n\n  def set_zone\n    @zone = \"west\"\n  end\nend\n",
    "app/views/b0/show.html.erb" => "<p><%= @zone.inspect %></p>\n",
    "app/models/zone_label.rb" => "class ZoneLabel\n  def initialize(context) = @context = context\n\n  def render(name = nil, **) = \"label\"\nend\n",
    "app/models/zone_page.rb" => "class ZonePage\n  def own = ZoneLabel.new(self).render\n  def held = [B0Controller]\nend\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["control: a class of the app writes the render", nil, "\"west\"", "Sigfactory::Views::B0Controller@zone"]
].freeze
