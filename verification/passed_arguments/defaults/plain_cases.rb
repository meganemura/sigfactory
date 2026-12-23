# The same causes in plain projects with a private method. Run with --env SIGFACTORY_CLOSED_WORLD=1: without it no default is read.
box = ->(body, more = "") { "class StowBox\n  #{body}\nend\n#{more}" }
SHAPE = "def go = stow_item\n  def size = 1\n  private\n  def stow_item(size = \"x\", item = "
FEED = "class Feeder\n  def feed(one) = yield(one)\nend\n"
SIG = "class Feeder\n  def feed: (String) { (String) -> void } -> void | (Float) { (Float) -> void } -> void\nend\n"
CASES = [
  ["control", box["def go = stow_item\n  def size = 1\n  private\n  def stow_item(item = size) = item"], "StowBox.new.go", "StowBox#go"],
  ["a block parameter of the name of a parameter", box["#{SHAPE}size.then { |size| size }) = item"], "StowBox.new.go", "StowBox#go"],
  ["a lambda parameter of the name of a parameter", box["#{SHAPE}->(size) { size }.call(size)) = item"], "StowBox.new.go", "StowBox#go"],
  ["a variable read before its write", box["def initialize\n    @first = stow_item\n    @size = 1\n  end\n  def go = @first\n  private\n  def stow_item(item = @size) = item"], "StowBox.new.go", "StowBox#stow_item"],
  ["the same read in the body", box["def initialize\n    @first = stow_item\n    @size = 1\n  end\n  def go = @first\n  private\n  def stow_item = @size"], "StowBox.new.go", "StowBox#stow_item"]
].freeze
