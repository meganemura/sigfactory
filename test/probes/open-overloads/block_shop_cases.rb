# A block of a call with an untyped argument keeps what it gets in a local. The
# overload the checker takes hands the block a String, and the app a Float.
SHOP = {
  "write" => {
    "app/models/feeder.rb" => "class Feeder\n  def feed(one) = yield(one)\nend\n",
    "sig/feeder.rbs" => "class Feeder\n  def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void\nend\n",
    "app/models/keep_box.rb" => "class KeepBox\n  def go = keep_item(1)\n  private def keep_item(item) = item\nend\n",
    "app/models/stow_box.rb" => "class StowBox\n  def go\n    held = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.feed(any) { |one| held = one }\n    stow_item(held)\n  end\n  private def stow_item(item) = item\nend\n"
  }
}.freeze
CASES = [
  ["OO1 a plain call", nil, "1", "KeepBox#keep_item(item)"],
  ["OO2 a block that hands on what the other overload gives", nil, "1.5", "StowBox#stow_item(item)"]
].freeze
