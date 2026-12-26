# `[*box]` asks the object for to_a, and Ruby calls it with no call of the
# name in the text. The signature of the class does not hold a to_a that a
# definer, a delegator, or method_missing answers, so the checker takes the
# object itself for the element.
# [name, source, run-time expression, target]
BOX = ->(body, last = "[*Box.new].last", more = "") { "#{more}class Box\n#{body.gsub(/^(?=.)/, "  ")}\nend\nclass Q\n  def go = #{last}\nend\n" }
CASES = [
  ["control: no to_a", BOX.("def size = 1", "[*\"a\"].last"), "Q.new.go", "Q#go"],
  ["def", BOX.("def to_a = [1]"), "Q.new.go", "Q#go"],
  ["define_method", BOX.("define_method(:to_a) { [1] }"), "Q.new.go", "Q#go"],
  ["def_delegator", BOX.("extend Forwardable\ndef_delegator :list, :to_a\ndef list = [1]", "[*Box.new].last", "require \"forwardable\"\n"), "Q.new.go", "Q#go"],
  ["def_delegator under another name", BOX.("extend Forwardable\ndef_delegator :list, :itself, :to_a\ndef list = [1]", "[*Box.new].last", "require \"forwardable\"\n"), "Q.new.go", "Q#go"],
  ["method_missing", BOX.("def method_missing(name, *) = name == :to_a ? [1] : super\ndef respond_to_missing?(name, all = false) = name == :to_a || super"), "Q.new.go", "Q#go"],
  ["attr_reader", BOX.("attr_reader :to_a\ndef initialize = @to_a = [1]"), "Q.new.go", "Q#go"],
  ["alias", BOX.("def list = [1]\nalias to_a list"), "Q.new.go", "Q#go"],
  ["Struct member", "Box = Struct.new(:to_a)\nclass Q\n  def go = [*Box.new([1])].last\nend\n", "Q.new.go", "Q#go"],
  ["module mixed in later", BOX.("def size = 1", "[*Box.new].last", "module Listed\n  def to_a = [1]\nend\n") + "Box.include(Listed)\n", "Q.new.go", "Q#go"],
  ["a singleton method", BOX.("def size = 1", "(box = Box.new; def box.to_a = [1]; [*box].last)"), "Q.new.go", "Q#go"],
  ["a call's argument", BOX.("define_method(:to_a) { [1] }", "[].push(*Box.new).last"), "Q.new.go", "Q#go"],
  ["a multiple write", BOX.("define_method(:to_ary) { [1, 2] }", "(a, _ = Box.new; a)"), "Q.new.go", "Q#go"],
  ["a splat write", BOX.("define_method(:to_a) { [1, 2] }", "(a, _ = *Box.new; a)"), "Q.new.go", "Q#go"],
  ["Array()", BOX.("define_method(:to_a) { [1] }", "Array(Box.new).last"), "Q.new.go", "Q#go"],
  ["a block's parameters", BOX.("define_method(:to_ary) { [1, 2] }", "[Box.new].map { |a, _| a }.last"), "Q.new.go", "Q#go"],
  ["flatten", BOX.("define_method(:to_ary) { [1, 2] }", "[Box.new].flatten.last"), "Q.new.go", "Q#go"],
  ["a double splat", BOX.("define_method(:to_hash) { { a: 1 } }", "{ **Box.new }[:a]"), "Q.new.go", "Q#go"],
  ["a when", BOX.("define_method(:to_a) { [Integer] }", "(case 1 when *Box.new then :one else \"no\" end)"), "Q.new.go", "Q#go"],
  ["a list of two", BOX.("define_method(:to_a) { [1] }", "([\"a\"] + [*Box.new]).last"), "Q.new.go", "Q#go"],
  ["a write of a splat", BOX.("define_method(:to_a) { [1] }", "(all = *Box.new; all.last)"), "Q.new.go", "Q#go"],
  ["control: a list by its text", BOX.("define_method(:to_a) { [1] }", "[*\"a b\".split].last"), "Q.new.go", "Q#go"]
].freeze
