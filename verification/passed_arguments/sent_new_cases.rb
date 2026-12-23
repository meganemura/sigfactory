# The ways of a text to run `new` of a class by its name. The target gives back what initialize took.
box = ->(more) { "class StowBox\n  attr_reader :item\n  def initialize(item) = @item = item\nend\nclass PackFirst\n  def go = StowBox.new(1)\nend\nclass PackCode\n  #{more}\nend\n" }
way = ->(name, more) { [name, box[more], "PackCode.new.build.item", "StowBox#item"] }
CASES = [
  ["control", box[""], "PackFirst.new.go.item", "StowBox#item"],
  way["send", "def build = StowBox.send(:new, \"x\")"],
  way["send a value with no type", "def pick(item) = StowBox.send(:new, item)\n  def build = pick(\"x\")"],
  way["public_send", "def build = StowBox.public_send(:new, \"x\")"],
  way["send a string", "def build = StowBox.send(\"new\", \"x\")"],
  way["__send__", "def build = StowBox.__send__(:new, \"x\")"],
  way["method object", "def build = StowBox.method(:new).call(\"x\")"],
  way["method object kept", "MAKE = StowBox.method(:new)\n  def build = MAKE.call(\"x\")"],
  way["method object as a block", "def build = [\"x\"].map(&StowBox.method(:new)).first"],
  way["method object by curry", "def build = StowBox.method(:new).to_proc.curry[\"x\"]"],
  way["try", "def build = [StowBox].map { |kind| kind.send(:new, \"x\") }.first"],
  way["symbol as a block", "def build = [StowBox].each_with_object(\"x\").map(&:new).first"],
  way["fold", "def build = [\"x\"].inject(StowBox, :new)"],
  way["send of a local class", "def build\n    kind = StowBox\n    kind.send(:new, \"x\")\n  end"],
  way["send in an own new", "def self.new(item = 1) = item == 1 ? super() : StowBox.send(:new, item)\n  def build = PackCode.new(\"x\")"]
].freeze
