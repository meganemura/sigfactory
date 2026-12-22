# An initializer gives the class an initialize that writes nothing.
# Only a booted app has files the check leaves out, and one such place can
# hold back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "config/initializers/crate.rb" => "Rails.application.config.to_prepare { Crate.class_eval { def initialize; end } }\n"
  }
}.freeze
CASES = [
  ["a crate whose initialize an initializer replaced", nil, "nil", "Crate#size"]
].freeze
