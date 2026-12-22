# Time.at, Hash[], and Date.today build an object of the class they are
# called on without its initialize, also where that class is the app's.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/stamp.rb" => "class Stamp < Time\n  def initialize\n    super()\n    @mark = 1\n  end\n\n  def mark = @mark\n\n  def self.start = at(0)\nend\n",
    "app/models/pocket.rb" => "class Pocket < Hash\n  def initialize\n    super()\n    @mark = 1\n  end\n\n  def mark = @mark\n\n  def self.start = self[]\nend\n",
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @mark = 1\n  end\n\n  def mark = @mark\nend\n"
  }
}.freeze
CASES = [
  ["a time built with at", nil, "nil", "Stamp#mark"],
  ["the variable of that time", nil, "nil", "Stamp@mark"],
  ["a hash built with []", nil, "nil", "Pocket#mark"],
  ["the variable of that hash", nil, "nil", "Pocket@mark"],
  ["a class of its own", nil, "1", "Crate@mark"]
].freeze
