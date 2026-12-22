# A file that the boot does not load prepends a module at its top level, and
# a method requires the file later. The facts hold no trace of the mixin, and
# OddZone defines zone.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_zone.rb" => "module OddZone\n  def zone = 7\nend\n",
    "lib/odd_change.rb" => "Time.singleton_class.prepend(OddZone)\n",
    "app/models/clock_probe.rb" => <<~RUBY
      class ClockProbe
        def fake = require("odd_change")

        def zone = Time.zone
      end
    RUBY
  }
}.freeze
CASES = [
  ["Time.zone after a method requires a file that prepends a module", nil, "7", "ClockProbe#zone"]
].freeze
