# A method written later, in a file the check leaves out, under a name that
# the library's own bodies call: a time less a day asks the length for `until`,
# an alias of `ago`.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/later.rb" => <<~RUBY,
      module Later
        def self.go = ActiveSupport::Duration.define_method(:until) { |*| "s" }
      end
    RUBY
    "app/models/moved_probe.rb" => <<~RUBY
      class MovedProbe
        def less = Time.current - 1.day
        def go = Later.go
      end
    RUBY
  }
}.freeze
CASES = [
  ["a time less a day once until is another method", nil, "\"s\"", "MovedProbe#less"]
].freeze
