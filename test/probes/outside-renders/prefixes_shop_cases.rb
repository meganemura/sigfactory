# A controller that finds its pages in another controller's folder, by
# local_prefixes, runs that page and not the callbacks of its controller.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/controllers/held_controller.rb" => "class HeldController < ActionController::Base\n  before_action { @zone = \"west\" }\n  before_action :set_zone\n  def show = nil\n\n  private\n\n  def set_zone\n    @zone = \"west\"\n  end\nend\n",
    "app/controllers/other_controller.rb" => "class OtherController < ActionController::Base\n  def self.local_prefixes = [\"held\"]\n  def show = nil\nend\n",
    "app/views/held/show.html.erb" => "<p><%= @zone.inspect %></p>\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["local_prefixes of another controller", nil, "nil", "Sigfactory::Views::HeldController@zone"]
].freeze
