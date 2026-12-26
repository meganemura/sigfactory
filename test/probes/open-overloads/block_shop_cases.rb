# A block or a lambda of a call with an untyped argument keeps what it gets in
# a local, or passes it on itself. The overload the checker takes hands it a
# String, and the app a Float.
SHOP = {
  "write" => {
    "app/models/feeder.rb" => "class Feeder\n  def feed(one) = yield(one)\n  def lend(one, run) = run.call(one)\nend\n",
    "sig/feeder.rbs" => "class Feeder\n  def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void\n  def lend: (String, ^(String) -> void) -> void | (Float, ^(Float) -> void) -> void\nend\n",
    "app/models/keep_box.rb" => "class KeepBox\n  def go = keep_item(1)\n  private def keep_item(item) = [item].first\nend\n",
    "app/models/stow_box.rb" => "class StowBox\n  def go\n    held = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.feed(any) { |one| held = one }\n    stow_item(held)\n  end\n  private def stow_item(item) = [item].first\nend\n",
    "app/models/pass_box.rb" => "class PassBox\n  def go\n    kept = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.feed(any) { |one| kept = pass_item(one) }\n    kept\n  end\n  private def pass_item(item) = [item].first\nend\n",
    "app/models/count_box.rb" => "class CountBox\n  def go\n    kept = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.feed(any) { kept = count_item(_1) }\n    kept\n  end\n  private def count_item(item) = [item].first\nend\n",
    "app/models/lend_box.rb" => "class LendBox\n  def go\n    kept = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.lend(any, ->(one) { kept = lend_item(one) })\n    kept\n  end\n  private def lend_item(item) = [item].first\nend\n"
  }
}.freeze
CASES = [
  ["OO1 a plain call", nil, "1", "KeepBox#keep_item(item)"],
  ["OO2 a block that hands on what the other overload gives", nil, "1.5", "StowBox#stow_item(item)"],
  ["OO3 a block that passes it on itself", nil, "1.5", "PassBox#pass_item(item)"],
  ["OO4 the same with a numbered parameter", nil, "1.5", "CountBox#count_item(item)"],
  ["OO5 a lambda among the arguments", nil, "1.5", "LendBox#lend_item(item)"]
].freeze
