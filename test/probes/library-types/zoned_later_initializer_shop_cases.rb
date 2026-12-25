# An initializer whose method, called after the boot, prepends a module of a
# library to a time, or writes a method on it. The check leaves such a file
# out, and the booted app holds nothing of what the method does.
# After Later.go Rails 8.1 gives a node of Arel for the time less a day, which
# a literal cannot say, so 1 stands for it: a type of a time holds neither.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/later.rb" => <<~RUBY,
      module Later
        def self.go = ActiveSupport::TimeWithZone.prepend(Arel::Math)
        def self.write = ActiveSupport::TimeWithZone.class_eval { def end_of_hour = nil }
      end
    RUBY
    "app/models/zoned_probe.rb" => <<~RUBY
      class ZonedProbe
        def at = Time.current
        def less = at - 1.day
        def got_hour_end = at.end_of_hour
        def go = Later.go
      end
    RUBY
  }
}.freeze
CASES = [
  ["a time less a day once a library's module is prepended", nil, "1", "ZonedProbe#less"],
  ["the end of the hour once a method writes it", nil, "nil", "ZonedProbe#got_hour_end"]
].freeze
