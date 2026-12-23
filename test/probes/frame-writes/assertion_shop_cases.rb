# A test hands an assertion of Active Support a string with a number in it,
# which writes a local of the frame of the assertion's block. The def that
# holds the block loses its type, and a def of another file keeps it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "require \"minitest\"\nrequire \"active_support/testing/assertions\"\n\nclass Crate\n  include Minitest::Assertions\n  include ActiveSupport::Testing::Assertions\n\n  def assertions = 0\n\n  def assertions=(count)\n  end\n\n  def size\n    x = 1\n    assert_no_changes(\"x = \#{2}\") { nil }\n    x\n  end\nend\n",
    "app/models/pallet.rb" => "class Pallet\n  def size\n    x = 1\n    x\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a local the string writes", nil, "2", "Crate#size"],
  ["control, a def of another file", nil, "1", "Pallet#size"]
].freeze
