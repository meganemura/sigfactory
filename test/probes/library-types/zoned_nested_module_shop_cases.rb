# A module that a block prepends to a zoned time's class when a class of the
# app is loaded, with no method of its own: it takes another module, which
# has one that the time answers.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/late_times.rb" => <<~RUBY,
      module OddYears
        def end_of_year = nil
      end

      module OddQuarters
        include OddYears
      end
      Rails.autoloaders.main.on_load("ZonedProbe") { [ActiveSupport::TimeWithZone].each { |kind| kind.prepend(OddQuarters) } }
    RUBY
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = Time.current
        def got_year = at.end_of_year
      end
    RUBY
  }
}.freeze
CASES = [
  ["end_of_year from a module that a prepended module takes", nil, "nil", "ZonedProbe#got_year"]
].freeze
