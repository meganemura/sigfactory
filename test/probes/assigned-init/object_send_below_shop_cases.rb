# frozen_string_literal: true

# A class below hands the method another name.
# The relay takes three arguments, since the shop's gems send names of
# their own with fewer.
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_relay.rb" => "class CrateRelay\n  def pass_crate(on, name, given) = on.send(name)\n  def go = pass_crate(Crate.new, :size, 1)\nend\n",
    "app/models/crate_relay_low.rb" => "class CrateRelayLow < CrateRelay\n  def pass_crate(on, name, given) = super(Crate, %w[al locate].join, given)\nend\n"
  }
}.freeze
CASES = [
  ["a class below that passes a computed name to super", nil, "nil", "Crate#size"]
].freeze
