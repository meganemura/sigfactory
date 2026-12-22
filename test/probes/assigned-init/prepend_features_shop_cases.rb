# A module puts itself ahead of a class with prepend_features, the call
# that Ruby's own prepend makes, so the class's initialize never runs.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/skip_size.rb" => "module SkipSize\n  def initialize\n  end\n\n  def self.install = prepend_features(Crate)\nend\n",
    "app/models/crate_setup.rb" => "class CrateSetup\n  def run = SkipSize.install\nend\n"
  }
}.freeze
CASES = [
  ["a crate behind a module that prepends itself", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"]
].freeze
