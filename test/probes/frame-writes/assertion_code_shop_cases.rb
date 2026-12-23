# What a test puts into the string it hands an assertion is code too. Here
# it asks a Proc of another file for its binding and writes a local there.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "require \"minitest\"\nrequire \"active_support/testing/assertions\"\n\nclass Crate\n  include Minitest::Assertions\n  include ActiveSupport::Testing::Assertions\n\n  def assertions = 0\n\n  def assertions=(count)\n  end\n\n  def check(callback)\n    name = \"binding.eval('x = :ok')\"\n    assert_no_changes(\"callback.\#{name}\") { nil }\n  end\nend\n",
    "app/models/pallet.rb" => "class Pallet\n  def size\n    x = 1\n    Crate.new.check(proc { x })\n    x\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a local of another file the string writes", nil, ":ok", "Pallet#size"]
].freeze
