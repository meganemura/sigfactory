# A method of an initializer that, called after the boot, writes a method of a
# library's class, or prepends a module of the app to it. The check leaves the
# file out, and the booted app holds nothing of what the method does.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/later.rb" => <<~RUBY,
      module QuietKeys
        def key?(*) = nil
      end

      module Later
        def self.replace = ActionController::Parameters.define_method(:permit!) { 1 }
        def self.go = ActionController::Parameters.prepend(QuietKeys)
        def self.write = ActionController::Parameters.class_eval { def to_s = nil }
      end
    RUBY
    "app/models/later_probe.rb" => <<~RUBY
      class LaterProbe
        def given = ActionController::Parameters.new("a" => "b")
        def marked = given.permit!
        def told = given.to_s
        def held = given.key?("a")
        def kept = given.include?("a")
      end
    RUBY
  }
}.freeze
CASES = [
  ["permit! replaced after boot", nil, "1", "LaterProbe#marked"],
  ["the text of params once a method writes to_s", nil, "nil", "LaterProbe#told"],
  ["whether params hold a key once a module is prepended", nil, "nil", "LaterProbe#held"],
  ["what neither changes", nil, "true", "LaterProbe#kept"]
].freeze
