# frozen_string_literal: true

# A name that takes a name of its own, with the argument behind it.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given) = on.send(name, given)\n  def go = pass_crate(Crate.new, :size, 1)\n  def drop = pass_crate(Crate.new, :remove_instance_variable, :@size)\nend\n"
  }
}.freeze
CASES = [
  ["a relay that removes the variable", nil, "nil", "Crate#size"]
].freeze
