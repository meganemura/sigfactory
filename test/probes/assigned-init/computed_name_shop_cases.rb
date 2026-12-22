# A symbol the code computes runs as a method where it is made a block.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_setup.rb" => "class CrateSetup\n  def run(name = %w[al locate].join.to_sym) = [Crate].map(&name).first\nend\n"
  }
}.freeze
CASES = [
  ["a crate built by a computed block", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"]
].freeze
