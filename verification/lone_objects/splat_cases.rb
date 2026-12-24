# frozen_string_literal: true

# A splat of an object calls its to_a, which the checker sees only where a
# def spells it.
S = ->(box, rest = "") { "class Box\n#{box}\nend\n#{rest}class Go\n  def go = [*Box.new].last\n  def two = [Box.new].flatten.last\n  def three\n    _a, b = Box.new\n    b\n  end\nend\n" }
KINDS = {
  "none" => ["  def one = 1", ""],
  "a def" => ["  def %s = [1, 2]", ""],
  "define_method" => ["  define_method(:%s) { [1, 2] }", ""],
  "def_delegator" => ["  require \"forwardable\"\n  extend Forwardable\n  def initialize = @l = [1, 2]\n  def_delegator :@l, :to_a, :%s", ""],
  "define_method outside" => ["  def one = 1", "Box.define_method(:%s) { [1, 2] }\n"],
  "method_missing" => ["  def method_missing(name, *) = name == :%s ? [1, 2] : super\n  def respond_to_missing?(*) = true", ""]
}
CASES = KINDS.flat_map do |kind, (box, rest)|
  [["#{kind}, a splat", S.(box.sub("%s", "to_a"), rest.sub("%s", "to_a")), "Go.new.go", "Go#go"],
   ["#{kind}, flatten", S.(box.sub("%s", "to_ary"), rest.sub("%s", "to_ary")), "Go.new.two", "Go#two"],
   ["#{kind}, a multiple write", S.(box.sub("%s", "to_ary"), rest.sub("%s", "to_ary")), "Go.new.three", "Go#three"]]
end.freeze
