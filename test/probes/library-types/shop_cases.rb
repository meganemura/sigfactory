# Ways past the premises of the types of small library methods: another
# default zone, a class's or a relation's variable written by the app, a
# flash that answers now itself, and headers given another object.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clock_probe.rb" => "class ClockProbe\n  def clear = (Time.zone_default = nil)\n\n  def zone = Time.zone\n\n  def current = Time.current.itself\nend\n",
    "app/models/table_probe.rb" => "class TableProbe < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def self.mark = (@arel_table = 7)\n\n  def self.table = arel_table\nend\n",
    "app/models/built_probe.rb" => "class BuiltProbe\n  def build(relation) = relation.instance_variable_set(:@arel, 7)\n\n  def arel = Order.all.tap { build(_1) }.arel\nend\n",
    "app/controllers/headers_probe_controller.rb" => "class HeadersProbeController < ActionController::Base\n  def change = response.instance_variable_set(:@headers, 7)\n\n  def given = response.headers\n\n  def own = headers\nend\n"
  },
  "insert" => [
    ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]
  ]
}.freeze
CASES = [
  ["Time.zone after its default is taken away", nil, "nil", "ClockProbe#zone"],
  ["Time.current after its default is taken away", nil, "Time.at(0)", "ClockProbe#current"],
  ["arel_table after a class writes its variable", nil, "7", "TableProbe.table"],
  ["arel after the app writes a relation's variable", nil, "7", "BuiltProbe#arel"],
  ["a response's headers after the app writes them", nil, "7", "HeadersProbeController#given"],
  ["a controller's headers after the app writes the response's", nil, "7", "HeadersProbeController#own"]
].freeze
