# frozen_string_literal: true

# Which classes a file that the check does not read may build. Each class
# takes one argument in initialize, which the checked code gives an Integer,
# and a script hands one of them a Symbol by one more way. A new on a value
# opens every class that takes what it passes, so the control takes two.
taker = ->(name, more = "") { "class #{name}\n  def initialize(item)\n    @kept = item\n  end\n\n  def kept = @kept\n  def self.one = new(1)\nend\n#{more}" }
SCRIPT = <<~'RUBY'
  #!/usr/bin/env ruby
  # Crate
  row = Object
  row.new(1, 2, 3)
  Struct.new(:word).new(:odd)
  FarAway.new(:odd)
  Aliased::SELF.new(:odd)
  Object.const_get("Worded").then { _1.new(:odd) }
  # The text gives the end of this name alone, and no method here ends so.
  row.send("#{ARGV[0]}_crate", :odd)
RUBY
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize(item, more)\n    @kept = item\n    @more = more\n  end\n\n  def kept = @kept\n  def self.one = new(1, 2)\nend\n",
    "app/models/distant.rb" => taker.("Distant", "FarAway = Distant\n"),
    "app/models/aliased.rb" => taker.("Aliased", "class Aliased\n  SELF = self\nend\n"),
    "app/models/worded.rb" => taker.("Worded"),
    "bin/builds" => SCRIPT
  }
}.freeze
CASES = [
  ["SN1 no new there passes two arguments", nil, "1", "Crate#kept"],
  ["SN2 a constant that holds the class", nil, ":odd", "Distant#kept"],
  ["SN3 a constant of its own that holds the class", nil, ":odd", "Aliased#kept"],
  ["SN4 the name in a string", nil, ":odd", "Worded#kept"]
].freeze
