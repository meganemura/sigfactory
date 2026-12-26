# A list whose first element leaves the file skips the mixer after it, until
# a method loads the file again.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_change.rb" => "[(return unless $odd_zone), Time.singleton_class.prepend(OddZone)]\n",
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
  ["Time.zone after a method loads again a file that left in the middle of a list", nil, "7", "ClockProbe#zone"]
].freeze
