# An initializer, which the check does not read, writes a local of a def of
# the app through the binding of a block.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def size\n    x = 1\n    hand { }\n    x\n  end\n\n  def hand(&blk) = Rails.application.config.x.fill.call(blk)\nend\n",
    "config/initializers/fill.rb" => "Rails.application.config.x.fill = ->(blk) { blk.binding.local_variable_set(:x, \"s\") }\n"
  }
}.freeze
CASES = [
  ["a local an initializer writes", nil, '"s"', "Crate#size"]
].freeze
