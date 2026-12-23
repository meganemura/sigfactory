# The block parameter of an open overload, kept in a local and passed to a private method: no switch is on.
SHOP = { "write" => {
  "app/models/feeder.rb" => "class Feeder\n  def feed(one) = yield(one)\nend\n",
  "sig/feeder.rbs" => "class Feeder\n  def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void\nend\n",
  "app/models/keep_box.rb" => "class KeepBox\n  def go = keep_item(1)\n  private def keep_item(item) = item\nend\n",
  "app/models/stow_box.rb" => "class StowBox\n  def go\n    held = nil\n    any = JSON.parse(\"[1.5]\").first\n    Feeder.new.feed(any) { |one| held = one }\n    stow_item(held)\n  end\n  private def stow_item(item) = item\nend\n"
} }.freeze
RUN = "StowBox.new.go"
CASES = [["o_private", nil, "1.5", "StowBox#stow_item(item)"], ["o_private control", nil, "1", "KeepBox#keep_item(item)"]].freeze
