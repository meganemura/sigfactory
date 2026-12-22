# A module that a method prepends by a local. The mixer names none, so it
# may be any module of the app, and OddZone defines zone.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/odd_zone.rb" => "module OddZone\n  def zone = 7\nend\n",
    "app/models/clock_probe.rb" => <<~RUBY
      class ClockProbe
        def fake
          mod = OddZone
          Time.singleton_class.prepend(mod)
        end

        def zone = Time.zone
      end
    RUBY
  }
}.freeze
CASES = [
  ["Time.zone after a method prepends a module by a local", nil, "7", "ClockProbe#zone"]
].freeze
