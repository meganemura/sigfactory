# A module that a block prepends to a zoned time's class when a class of the
# app is loaded, whose hook writes a method that the time answers.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/late_times.rb" => <<~RUBY,
      module OddMonths
        def self.prepended(base)
          base.class_eval { def end_of_year = nil }
        end
      end
      Rails.autoloaders.main.on_load("ZonedProbe") { [ActiveSupport::TimeWithZone].each { |kind| kind.prepend(OddMonths) } }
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
  ["end_of_year from the hook of a prepended module", nil, "nil", "ZonedProbe#got_year"]
].freeze
