# frozen_string_literal: true

# A value whose parts the checker knows, other than an array, a hash, or a
# set: a tuple, a record, and a class of another name with type arguments.
# A write through a computed name or another name of the value leaves the
# type the checker gave its parts wrong. The last rows change nothing and
# keep their types. The rows with a letter outside ASCII on the line hold
# the column a write is looked up by: Prism counts bytes, the checkers
# characters.
def self.q(body) = "class Q\n  def get(x = nil)\n#{body.gsub(/^/, "    ")}\n  end\nend"

CELL = "class Cell\n  def initialize(value) = @value = value\n  def get = @value\n  def put(value) = @value = value\nend\n"
CELL_SIG = "class Cell[T]\n  def initialize: (T value) -> void\n  def get: () -> T\n  def put: (T value) -> void\nend\n"
def self.cell(body) = { "probe.rb" => "#{CELL}#{q(body)}", "sig/cell.rbs" => CELL_SIG }

CASES = [
  ["a tuple sent a store", q("pair = 7.divmod(2)\npair.send(:[]=, 0, \"abc\")\npair[0]"), "Q.new.get"],
  ["a tuple filled under another name", q("pair = 7.divmod(2)\nother = pair\nother.public_send(:fill, \"abc\")\npair[0]"), "Q.new.get"],
  ["a tuple stored an untyped value", q("pair = 7.divmod(2)\npair[0] = x\npair[0]"), "Q.new.get(\"abc\")"],
  ["a tuple or nil", q("pair = \"ab\".then { 7.divmod(2) if x }\npair&.send(:[]=, 0, \"abc\")\npair&.first"), "Q.new.get(1)"],
  ["a tuple in an instance variable", "class Q\n  def initialize = @pair = 7.divmod(2)\n  def put = @pair.send(:[]=, 0, \"abc\")\n  def get = @pair[0]\nend", "Q.new.tap(&:put).get"],
  ["a queue", q("queue = Thread::Queue.new([1])\nqueue.public_send(:push, \"abc\")\nqueue.pop\nqueue.pop"), "Q.new.get"],
  ["a record", q("row = { a: 1 }\nrow.public_send(:store, :a, \"abc\")\nrow[:a]"), "Q.new.get"],
  ["an array after a letter outside ASCII", q("\"\u3042\"; list = \"abc\".chars\nlist.send(:push, 7)\nlist.last"), "Q.new.get"],
  ["an array beside a local of such a name", q("\u500B\u6570 = 0; list = \"abc\".chars\nlist.send(:push, 7)\nlist.fetch(3)"), "Q.new.get"],
  ["a class of the app with a type argument", cell("cell = Cell.new(1)\ncell.send(:put, \"abc\")\ncell.get"), "Q.new.get"],
  ["such a class under another name", cell("cell = Cell.new(1)\nother = cell\nother.public_send(:put, \"abc\")\ncell.get"), "Q.new.get"],
  ["such a class stored an untyped value, after a letter outside ASCII", cell("\"\u3042\"; cell = Cell.new(1)\ncell.put(x)\ncell.get"), "Q.new.get(\"abc\")"],
  ["control: such a class", cell("cell = Cell.new(1)\ncell.get"), "Q.new.get"],
  ["control: a tuple", q("pair = 7.divmod(2)\npair[0]"), "Q.new.get"],
  ["control: an array after a letter outside ASCII", q("\"\u3042\"; list = \"abc\".chars\nlist.last"), "Q.new.get"]
].freeze
