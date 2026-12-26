# The ERB of a configuration file gives a class method a computed name, so it
# is allocate, which runs no initialize. The checked caller spells new.
# Only a booted app has files the check leaves out, and one such place can
# hold back every class, so each case has a file of its own.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => "class Crating\n  def self.build(on, name) = on.public_send(name)\n  def self.crate = build(Crate, :new)\nend\n",
    "config/crates.yml" => "shared:\n  size: <%= ($crate = Crating.build(Crate, %w[al locate].join)).class.name.size %>\n"
  }
}.freeze
CASES = [
  ["a crate built by a name a configuration file gives", nil, "nil", "Crate#size"]
].freeze
