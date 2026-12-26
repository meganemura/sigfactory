# A file that the boot runs skips a statement, and a method loads the file
# again when the statement runs. The facts hold no trace of the mixin, and
# OddZone defines zone.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_change.rb" => "while $odd_zone\n  Time.singleton_class.prepend(OddZone)\n  break\nend\n",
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
  ["Time.zone after a method loads again a file whose loop the boot skipped", nil, "7", "ClockProbe#zone"]
].freeze
