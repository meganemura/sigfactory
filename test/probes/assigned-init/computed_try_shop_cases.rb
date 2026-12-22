# Active Support's try calls a class method by a computed name, which hands
# allocate to a method whose visible callers all name new.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crate_loader.rb" => "class CrateLoader\n  def self.load(records, direction) = records.public_send(direction)\n\n  def first = CrateLoader.load(Crate, :new)\nend\n",
    "app/models/crate_setup.rb" => "class CrateSetup\n  def run = CrateLoader.new.class.try(\"lo\" + \"ad\", Crate, %w[al locate].join.to_sym)\nend\n"
  }
}.freeze
CASES = [
  ["a crate built behind a computed try", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"]
].freeze
