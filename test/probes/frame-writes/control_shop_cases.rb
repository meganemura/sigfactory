# A def hands its block to a method that only calls it, and another method
# reads a local through a binding.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def size\n    x = 1\n    hand { }\n    x\n  end\n\n  def hand(&blk) = blk.call\n\n  def self.kept(class:) = binding.local_variable_get(:class)\nend\n"
  }
}.freeze
CASES = [
  ["control, a block that is only called", nil, "1", "Crate#size"]
].freeze
