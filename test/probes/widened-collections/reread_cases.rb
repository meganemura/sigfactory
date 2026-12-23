# frozen_string_literal: true

# A def changes a list under a name that it got through a wrap, a block, or an exit, and reads
# the list again from the object that holds it.
FILES = { "src.rb" => "class Src\n  def initialize = @l = [1]\n  def items = @l\nend\n", "sig/src.rbs" => "class Src\n  def items: () -> ::Array[::Integer]\nend\n" }.freeze
CHANGES = [
  "a = (@v = S); a << 'x'",
  "a = (while true do break S end); a << 'x'",
  "a = ->() { S }.call; a << 'x'",
  "a = Array(S); a << 'x'",
  "a = Array.new(1) { S }.first; a << 'x'",
  "a = Array.new(1, S).first; a << 'x'",
  "a = Hash.new { S }[1]; a << 'x'",
  "a = [1].each { break S }; a << 'x'",
  "a = [1].map { S }.first; a << 'x'",
  "a = [2].each_with_object(S) { 1 }; a << 'x'",
  "a = [2].inject(S) { |m, _| m }; a << 'x'",
  "a = [S, 1] => [q, _w]; q << 'x'",
  "a = [S].cycle.first; a << 'x'",
  "a = [S].each.next; a << 'x'",
  "a = [S].find { true }; a << 'x'",
  "a = [S].lazy.map { _1 }.first; a << 'x'",
  "a = [S].min_by(&:size); a << 'x'",
  "a = [S].partition { true }.first.first; a << 'x'",
  "a = [S].rotate[0]; a << 'x'",
  "a = [S].sample; a << 'x'",
  "a = [S].select { true }.first; a << 'x'",
  "a = [S].to_h { [1, _1] }[1]; a << 'x'",
  "a = [S].values_at(0).first; a << 'x'",
  "a = [[1]].push(S).last; a << 'x'",
  "a = [[3]].fetch(9) { S }; a << 'x'",
  "a = [[3]].fetch(9, S); a << 'x'",
  "a = []; a << S; a.last << 'x'",
  "a = loop { break S }; a << 'x'",
  "a = { a: [1] }.fetch(:b) { S }; a << 'x'",
  "a = { j: [1] }.merge(k: S)[:k]; a << 'x'",
].freeze

# The same with a list of a class below Array, whose name says nothing of its
# elements.
BELOW = {
  "src.rb" => "class Bag < Array\nend\nclass Src\n  def initialize = @l = Bag.new([1])\n  def items = @l\nend\n",
  "sig/src.rbs" => "class Bag < ::Array[::Integer]\nend\nclass Src\n  def items: () -> Bag\nend\n"
}.freeze
HELD_BELOW = ["a = Array(S); a << 'x'", "a = [[1]].push(S).last; a << 'x'", "a = [[3]].fetch(9, S); a << 'x'", "a = []; a << S; a.last << 'x'"].freeze

# Another way to read the list again.
READS = {
  "a default" => "b = nil; b ||= o.items; b.last",
  "another name" => "b = o.items; b.last",
  "a splat" => "[*o.items].last",
  "a condition" => "(b = o.items) ? b.last : nil",
  "a branch" => "case o.items when Array then o.items.last end",
  "a rescue" => "(o.items rescue []).last"
}.freeze

item = lambda do |name, files, change, read|
  lines = ["o = Src.new", *change.gsub(/(?<![A-Za-z:])S(?![A-Za-z])/, "o.items").split("; "), *read.split("; ")]
  [name, files.merge("probe.rb" => "require_relative \"src\"\nclass Q\n  def go(f = false)\n#{lines.map { "    #{_1}\n" }.join}  end\nend\n"), "Q.new.go", "Q#go"]
end
# The changed list comes from a variable, and an object that the author typed
# gives the same list.
KEPT = { "filled at once" => "@w = [s.items]", "filled after" => "@w = []; @w << s.items" }.map do |name, fill|
  ["a variable #{name}", FILES.merge("sig/q.rbs" => "class Q\n  attr_reader held: Src\nend\n", "probe.rb" => "require_relative \"src\"\nclass Q\n  attr_reader :held\n  def initialize(s) = (@held = s; #{fill})\n  def go = (a = @w.first; a << 'x'; held.items.last)\nend\n"), "Q.new(Src.new).go", "Q#go"]
end.freeze

CASES = [
  *KEPT,
  *CHANGES.map { item.(_1, FILES, _1, "o.items.last") },
  *HELD_BELOW.map { item.("below, #{_1}", BELOW, _1, "[o.items].flat_map { |e| e }.last") },
  *READS.map { |name, read| item.("read by #{name}", FILES, "a = [S].first; a << 'x'", read) },
  # The list comes through a block of a call whose receiver has typed elements.
  *["[o.items].each { |a| b = a; b << 'x'; return a.last }", "[o.items].tap { |a, _| b = a; b << 'x'; return a.last }", "o.items.then { |a| b = a; b << 'x'; return a.last }"].map do |change|
    ["a block, #{change}", FILES.merge("probe.rb" => "require_relative \"src\"\nclass Q\n  def go(f = false)\n    o = Src.new\n    #{change}\n  end\nend\n"), "Q.new.go", "Q#go"]
  end,
  # The object that holds the list goes through a list of its own, whose note
  # takes the type of what comes out of it away.
  *["w = [o]; a = w.first.items; a << 'x'", "w = [o]; w.last.items.push('x')", "w = [o]; w.each { |s| s.items << 'x' }", "w = []; w << o; a = w[0].items; a << 'x'", "h = { k: o }; a = h[:k].items; a << 'x'",
    "w = [o]; b = w.map(&:items); b.first << 'x'", "a = [o].map(&:items).first; a << 'x'", "@w = [o]; a = @w.first.items; a << 'x'", "w = [o.items]; w.first << 'x'"].map { item.("held, #{_1}", FILES, _1, "o.items.last") },
  # A def that reads it once keeps what no element gives.
  item.("one read", FILES, "a = S; a << 'x'", "a.size")
].freeze
