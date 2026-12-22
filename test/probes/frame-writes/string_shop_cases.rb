# A string that runs in the def writes its local, and one that writes none
# leaves the locals of its def as they are.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def size\n    x = 1\n    instance_eval(\"x = 's'\")\n    x\n  end\n\n  def weight\n    x = 1\n    x\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a local a string writes", nil, '"s"', "Crate#size"],
  ["control, a def beside it", nil, "1", "Crate#weight"]
].freeze
