# frozen_string_literal: true

# The default of the name is computed.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, given, more, name = %w[al locate].join) = on.send(name)\n  def go = pass_crate(Crate.new, 1, 1, :size)\n  def bare = pass_crate(Crate, 1, 1)\nend\n"
  }
}.freeze
CASES = [
  ["a relay whose default is computed", nil, "nil", "Crate#size"]
].freeze
