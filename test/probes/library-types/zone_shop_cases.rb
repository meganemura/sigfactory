# A zone of the request's own whose now is not Active Support's: an object
# of a subclass that defines it, and one with a method of its own.
# The values are what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_clock.rb" => "class OddClock\n  class Zone < ActiveSupport::TimeZone\n    def now = 7\n  end\n\n  def by_class = Time.use_zone(Zone.create(\"UTC\")) { read_current }\n\n  def read_current = Time.current\n\n  def read_now = Time.zone.now\nend\n"
  }
}.freeze
CASES = [
  ["Time.current in a zone of a class that defines now", nil, "7", "OddClock#read_current"],
  ["Time.zone.now in a zone of a class that defines now", nil, "7", "OddClock#read_now"]
].freeze
