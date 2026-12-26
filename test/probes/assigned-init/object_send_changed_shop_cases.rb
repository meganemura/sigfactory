# frozen_string_literal: true

# The body gives the name another value before the send.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given)\n    name = %w[al locate].join if given\n    on.send(name)\n  end\n  def go = pass_crate(Crate.new, :size, 1)\nend\n"
  }
}.freeze
CASES = [
  ["a relay that writes its name again", nil, "nil", "Crate#size"]
].freeze
