# frozen_string_literal: true

# A method that gives back what its block gives is typed `[Given] () { () -> Given } -> Given`, which
# holds any value, so what counts is which defs get it: not one whose block can end early, whose
# value code can change on the way, or that gives another value on some way.
item = lambda do |name, body, expression = "Q.new.go", call: "held { 1 }", more: "", target: "Q#held"|
  [name, { "probe.rb" => "class Q\n#{body.lines.map { "  #{_1}" }.join}\n  def go = #{call}\n#{more.lines.map { "  #{_1}" }.join}\nend\n" }, expression, target]
end

CASES = [
  item.("a yield alone", "def held = yield"),
  item.("in an ensure", "def held\n  @a = 1\n  yield\nensure\n  @a = 2\nend"),
  item.("through a local", "def held\n  v = yield\n  @a = 1\n  v\nend"),
  item.("through a library's block", "def held = File.open(__FILE__) { yield }"),
  item.("through another of the kind", "def held = inner { yield }\ndef inner = yield"),
  item.("a block that a list drops", "def held = [1].each { yield }"),
  item.("nil on a way", "def held = @a ? nil : yield"),
  item.("another value on a way", "def held = @a ? 1 : yield", call: "held { 'x' }"),
  item.("a next in the caller's block", "def held = yield", call: "held { next 'x' if @a.nil?; 1 }"),
  item.("a break in the caller's block", "def held = yield", call: "held { break 'x' if @a.nil?; 1 }"),
  item.("a next in another caller's block", "def held = yield", more: "def other = held { next 'x' if @a.nil?; 1 }"),
  item.("a lambda as the block", "def held = yield", call: "held(&-> { return 'x' if @a.nil?; 1 })"),
  item.("a proc that ends early", "def held = yield", call: "(b = proc { next 'x'; 1 }; held(&b))"),
  item.("no block", "def held = block_given? ? yield : 'x'", call: "held"),
  item.("an override below", "def held = yield", "P.new.go", more: "end\nclass P < Q\n  def held = 'x'"),
  item.("a next in the def's own block", "def held = inner { next 'x' if @a.nil?; yield }\ndef inner = yield"),
  item.("a value changed on the way", "def held\n  v = yield\n  v << 'x'\n  v\nend", "Q.new.go.last", call: "held { [1] }"),
  item.("a value handed to another method on the way", "def held\n  v = yield\n  add(v)\n  v\nend\ndef add(v) = v << 'x'", "Q.new.go.last", call: "held { [1] }"),
  item.("a local written again", "def held\n  v = yield\n  v = 'x' if @a.nil?\n  v\nend"),
  item.("a local written again in a block", "def held\n  v = yield\n  [1].each { v = 'x' }\n  v\nend"),
  item.("a local written again by a pattern", "def held\n  v = yield\n  ['x'] => [v]\n  v\nend"),
  item.("a return in an ensure", "def held\n  yield\nensure\n  return 'x'\nend"),
  item.("a rescue that gives another", "def held\n  yield\nrescue StandardError\n  'x'\nend", call: "held { raise 'no' if @a.nil?; 1 }"),
  item.("a block kept for later", "def held(&block)\n  @b = block\n  yield\nend"),
  item.("a library's method that the app replaces", "def held = File.open(__FILE__) { yield }", more: "end\nclass File\n  def self.open(*) = 'x'"),
  item.("a store that the def gives up", "def held = store.transaction { |one| one.abort if @a.nil?; yield }\ndef store = PStore.new(\"/tmp/one.pstore\")").then { |name, files, *rest| [name, files.transform_values { "require \"pstore\"\n#{_1}" }, *rest] },
  item.("a lock that keeps what the first block gave", "def held = Ractor.store_if_absent(:probed) { yield }", "Q.new.then { |q| q.held { :one }; q.go }")
].freeze
