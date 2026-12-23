# frozen_string_literal: true

# Two sends in one body, one of a name that no caller writes.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given)\n    [on.send(name), Crate.send(%w[al locate].join)]\n  end\n  def go = pass_crate(Crate.new, :size, 1)\nend\n"
  }
}.freeze
CASES = [
  ["a relay with a second send", nil, "nil", "Crate#size"]
].freeze
