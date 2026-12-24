# frozen_string_literal: true

# A list that a hand-written signature types, changed under one name and read
# by the method that gives it. The change goes through a list that holds the list.
FILES = { "src.rb" => "class Src\n  def initialize = @l = [1]\n  def items = @l\nend\n", "sig/src.rbs" => "class Src\n  def items: () -> ::Array[::Integer]\nend\n" }.freeze
B = {
  "wrap, first" => "w = [o]; a = w.first.items; a << 'x'; o.items.last",
  "wrap, first, no name" => "w = [o]; w.first.items << 'x'; o.items.last",
  "wrap, last, push" => "w = [o]; w.last.items.push('x'); o.items.last",
  "wrap, index" => "w = [o]; a = w[0].items; a << 'x'; o.items.last",
  "wrap, each" => "w = [o]; w.each { |s| s.items << 'x' }; o.items.last",
  "wrap, each, name" => "w = [o]; w.each { |s| a = s.items; a << 'x' }; o.items.last",
  "wrap changed itself" => "w = [o]; w << o; a = w.first.items; a << 'x'; o.items.last",
  "wrap changed, read by the wrap" => "w = [o]; w << o; a = o.items; a << 'x'; w.first.items.last",
  "list filled" => "w = []; w << o; a = w.first.items; a << 'x'; o.items.last",
  "list filled, each" => "w = []; w << o; w.each { |s| a = s.items; a << 'x' }; o.items.last",
  "hash" => "h = { k: o }; a = h[:k].items; a << 'x'; o.items.last",
  "hash filled" => "h = {}; h[:k] = o; a = h[:k].items; a << 'x'; o.items.last",
  "no name for the wrap" => "a = [o].first.items; a << 'x'; o.items.last",
  "map" => "w = [o]; b = w.map { |s| s.items }; b.first << 'x'; o.items.last",
  "map, &:" => "w = [o]; b = w.map(&:items); b.first << 'x'; o.items.last",
  "flat list of lists" => "w = [o.items]; w.first << 'x'; o.items.last",
  "ivar wrap" => "@w = [o]; a = @w.first.items; a << 'x'; o.items.last",
}
CTL = ->(b) { b.gsub(/ << .x./, ".size").gsub(/push\(.x.\)/, "size") }
CASES = B.flat_map { |n, b| [[n, b], ["CONTROL #{n}", CTL.(b)]] }.map { |n, b| [n, FILES.merge("q.rb" => "class Q\n  def go\n    o = Src.new\n    #{b}\n  end\nend\n"), "Q.new.go", "Q#go"] }.freeze
