# A library's reader that code replaces on one object, and a writer that a
# file the check leaves out calls. A second app with other forms is in
# relayed_shop_cases.rb, since one form takes the reader's type everywhere.
# The values are what Rails 8.1 gives at run time: the action runs before
# the read, and the Rake task before the zone is read.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clock_probe.rb" => "class ClockProbe\n  def fake = Time.define_singleton_method(:current) { 7 }\n\n  def zone = Time.zone\n\n  def current = Time.current\nend\n",
    "app/controllers/heads_controller.rb" => "class HeadsController < ActionController::Base\n  def go\n    res = response\n    def res.headers = 7\n    define_singleton_method(:request) { 7 }\n    read\n  end\n\n  def read = request\n\n  def heads = headers\nend\n",
    "lib/tasks/zoneless.rake" => "task(zoneless: :environment) { Time.zone_default = nil }\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["Time.zone after a Rake task takes its default away", nil, "nil", "ClockProbe#zone"],
  ["Time.current after a singleton method on Time", nil, "7", "ClockProbe#current"],
  ["a controller's headers after a def on the response", nil, "7", "HeadsController#heads"],
  ["a controller's request after a singleton method on it", nil, "7", "HeadsController#read"]
].freeze
