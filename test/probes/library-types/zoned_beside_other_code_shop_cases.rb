# Code beside a moved time that has a method the time's body calls: in a
# module that a block mixes in when a class is loaded, and
# on Time in a migration's file.
# A method of the migration itself changes no time.
# The value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "db/migrate/20250101000000_add_clocks.rb" => <<~RUBY,
      class AddClocks < ActiveRecord::Migration[8.1]
        def change = nil
        def year = nil
      end

      module LateHours
        def beginning_of_hour = nil
      end

      class ::Time
        def end_of_hour = nil
      end
    RUBY
    "config/initializers/late_minutes.rb" => <<~RUBY,
      module OddMinutes
        def end_of_minute = nil
      end
      Rails.autoloaders.main.on_load("ZonedProbe") { [ActiveSupport::TimeWithZone].each { |kind| kind.prepend(OddMinutes) } }
    RUBY
    "config/initializers/late_hours.rb" => <<~RUBY,
      Rails.autoloaders.main.on_load("ZonedProbe") { Time.prepend(LateHours) }
    RUBY
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = Time.current
        def got_hour = at.beginning_of_hour
        def got_hour_end = at.end_of_hour
        def got_minute = at.end_of_minute
        def kept = at.year
      end
    RUBY
  }
}.freeze
CASES = [
  ["a module of a migration's file that a block prepends to Time", nil, "nil", "ZonedProbe#got_hour"],
  ["a def on Time in a migration's file", nil, "nil", "ZonedProbe#got_hour_end"],
  ["a module that a block prepends to a class it does not name", nil, "nil", "ZonedProbe#got_minute"],
  ["the year, which only a migration has beside a time", nil, "2026", "ZonedProbe#kept"]
].freeze
