# Two calls by names the text does not spell give the binding of a block and
# write through it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def size\n    x = 1\n    hand { }\n    x\n  end\n\n  def hand(&blk) = blk.public_send(%w[bin ding].join).public_send(%w[local variable set].join(\"_\"), :x, \"s\")\nend\n"
  }
}.freeze
CASES = [
  ["a local two computed names write", nil, '"s"', "Crate#size"]
].freeze
