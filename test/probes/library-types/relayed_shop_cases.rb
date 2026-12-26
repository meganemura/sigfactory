# A class that passes a writer it does not have on to a controller, a def
# on Time inside a method, and a template that writes the response.
# The values are what Rails 8.1 gives at run time, after the action ran.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/relay.rb" => "class Relay\n  class << self\n    attr_accessor :target\n\n    def method_missing(name, *all) = target.public_send(name, *all)\n  end\nend\n",
    "app/models/clock_probe.rb" => "class ClockProbe\n  def fake\n    def Time.zone = 7\n  end\n\n  def zone = Time.zone\nend\n",
    "app/controllers/heads_controller.rb" => "class HeadsController < ActionController::Base\n  def go\n    Relay.target = self\n    Relay.request = 7\n    read\n  end\n\n  def read = request\n\n  def answer = response\nend\n",
    "app/views/heads/go.html.erb" => "<% controller.response = 7 %>\n"
  },
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [
  ["a controller's request after a class forwards its writer", nil, "7", "HeadsController#read"],
  ["Time.zone after a def on Time in a method", nil, "7", "ClockProbe#zone"],
  ["a controller's response after a template writes it", nil, "7", "HeadsController#answer"]
].freeze
