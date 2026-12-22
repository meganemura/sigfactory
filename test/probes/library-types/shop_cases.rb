# Ways past the premises of the types of small library methods: another
# default zone, and headers given another object. The pool of a class may be
# given a method of its own too, so connection has no type.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clock_probe.rb" => "class ClockProbe\n  def clear = (Time.zone_default = nil)\n\n  def zone = Time.zone\n\n  def current = Time.current.itself\nend\n",
    "app/models/held_probe.rb" => "class HeldProbe < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def self.swap\n    pool = connection_pool\n    def pool.lease_connection = 7\n    def pool.active_connection = 7\n  end\n\n  def self.held = connection\nend\n",
    "app/controllers/headers_probe_controller.rb" => "class HeadersProbeController < ActionController::Base\n  def change = response.instance_variable_set(:@headers, 7)\n\n  def given = response.headers\n\n  def own = headers\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["Time.zone after its default is taken away", nil, "nil", "ClockProbe#zone"],
  ["Time.current after its default is taken away", nil, "Time.at(0)", "ClockProbe#current"],
  ["connection after the app gives the pool a method", nil, "7", "HeldProbe.held"],
  ["a response's headers after the app writes them", nil, "7", "HeadersProbeController#given"],
  ["a controller's headers after the app writes the response's", nil, "7", "HeadersProbeController#own"]
].freeze
