# A zone of the request's own that holds a now of its own.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_clock.rb" => "class OddClock\n  def zone = Time.zone.dup.tap { |zone| zone.define_singleton_method(:now) { 7 } }\n\n  def read_current = Time.current\n\n  def read_now = Time.zone.now\nend\n"
  }
}.freeze
CASES = [
  ["Time.current in a zone with a now of its own", nil, "7", "OddClock#read_current"],
  ["Time.zone.now in a zone with a now of its own", nil, "7", "OddClock#read_now"]
].freeze
