# The boot mixes in a module whose body skips a definition, and a method loads
# the file again when the definition runs.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_change.rb" => "module OddLate\n  define_method(:zone) { 7 } if $odd_zone\nend\nTime.singleton_class.prepend(OddLate)\n",
    "app/models/odd_zone.rb" => "module OddZone\n  def zone = 7\nend\n",
    "app/models/clock_probe.rb" => <<~RUBY
      class ClockProbe
        def fake
          $odd_zone = true
          load "config/initializers/odd_change.rb"
        end

        def zone = Time.zone
      end
    RUBY
  }
}.freeze
CASES = [
  ["Time.zone after a module that the boot mixed in gets the method later", nil, "7", "ClockProbe#zone"]
].freeze
