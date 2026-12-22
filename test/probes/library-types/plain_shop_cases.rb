# The same readers where nothing writes past them: each type is written,
# and holds the value a run gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/clock_probe.rb" => "class ClockProbe\n  def zone = Time.zone\n\n  def current = Time.current\n\n  def now = Time.zone.now\nend\n"
  }
}.freeze
CASES = [
  ["Time.zone", nil, "Instance[%w[ActiveSupport::TimeZone Object]]", "ClockProbe#zone"],
  ["Time.current", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "ClockProbe#current"],
  ["Time.zone.now", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "ClockProbe#now"]
].freeze
