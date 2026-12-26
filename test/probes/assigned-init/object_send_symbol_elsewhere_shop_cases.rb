# frozen_string_literal: true

# A script writes the name that builds an object with no initialize.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given) = on.send(name)\n  def go = pass_crate(Crate.new, :size, 1)\nend\n",
    "bin/crate_relay" => "#!/usr/bin/env ruby\nCrateRelay.new.pass_crate(Crate, :allocate, 1)\n"
  }
}.freeze
CASES = [
  ["a relay that a script gives allocate", nil, "nil", "Crate#size"]
].freeze
