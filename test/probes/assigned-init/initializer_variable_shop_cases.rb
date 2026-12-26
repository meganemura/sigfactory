# An initializer sets the variable of a crate by name.
# Only a booted app has files the check leaves out, and one such place can
# hold back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "config/initializers/crate.rb" => "Rails.application.config.to_prepare { ($crate = Crate.new).instance_variable_set(:@size, nil) }\n"
  }
}.freeze
CASES = [
  ["a crate whose variable an initializer cleared", nil, "nil", "Crate#size"]
].freeze
