# frozen_string_literal: true

# The name is itself a send, whose own name stands behind it.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given) = on.send(name, given)\n  def go = pass_crate(Crate, :send, :allocate)\nend\n"
  }
}.freeze
CASES = [
  ["a relay that sends a send", nil, "nil", "Crate#size"]
].freeze
