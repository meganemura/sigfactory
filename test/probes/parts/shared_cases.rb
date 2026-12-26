# frozen_string_literal: true

# A collection that changes where the checker does not say that it does: a
# call that changes a list gives the list back, another list holds the same
# tuples under a type with no tuple in it, and a method of Ruby hands an
# element to the `==`, the `===`, or the `eql?` of what it is given. The
# controls are calls of the same kinds that change nothing.
def self.q(body, more = "") = "#{CUT}class Q\n#{more.gsub(/^(?=.)/, "  ")}  def hold = yield\n  def run\n#{body.gsub(/^/, "    ")}\n  end\nend\n"

CUT = <<~RUBY
  class Cut
    def to_ary = [1]
    def hash = [3, 1.5].hash
    def cut(other) = (other.shift if other.is_a?(Array) && !other.empty?; false)
    def ==(other) = cut(other)
    def ===(other) = cut(other)
    def eql?(other) = cut(other)
  end
  class Grow
    def grow(other) = (other.push(1) if other.is_a?(Array); false)
    def ==(other) = grow(other)
  end
RUBY

BACK = {
  "a store" => "hold { xs << \"c\" }.push(1)", "a sort" => "hold { xs.sort! }.push(1)", "a clear" => "hold { xs.clear }.push(1)", "a case" => "case xs << \"c\"\nwhen ->(b) { b.push(1) } then 1\nend",
  "a store in a store" => "(xs << \"c\").public_send(:push, 1)", "a choice" => "(rand > 2 ? [] : xs).push(1)", "a choice handed on" => "Grow.new.grow(rand > 2 ? [] : xs)",
  "an iterator of the app" => "each { xs << \"c\" }", "an enumerator" => "[1].map.each { xs << \"c\" }.first.push(1)"
}.map { |name, body| ["given back: #{name}", q("xs = \"a b\".split\n#{body}\nxs.last", "def each = yield(1).push(1)\n"), "Q.new.run", "Q#run"] }

SHARED = {
  "a sum of lists" => "ys = xs + []\nys.last.shift", "a range" => "ys = xs[0..]\nys.last.shift", "a union" => "ys = xs | []\nys.last.shift", "a group" => "ys = xs.group_by { 1 }[1]\nys.last.shift", "a slice" => "ys = xs.each_slice(1).first\nys.last.shift",
  "with no name" => "(xs | []).last.shift", "a choice" => "(nil || xs[0..]).last.shift", "an element's name" => "y = (xs | []).first\ny.shift", "a block's end" => "ys = xs | []\nhold { ys.last }.shift", "a block" => "(xs | []).each { |y| y.shift }", "a for" => "for y in xs | [] do y.shift end",
  "a variable of the object" => "@ys = xs | []\ncut_ys", "a method" => "low(xs | [])"
}.map { |name, body| ["shared: #{name}", q("xs = [7.5].map { |x| x.divmod(2) }\n#{body}\nxs.last&.first", "def cut_ys = @ys.last.shift\ndef low(ys) = ys.last.shift\n"), "Q.new.run", "Q#run"] }

ASKED = {
  "include?" => "xs.include?(Cut.new)", "count" => "xs.count(Cut.new)", "any?" => "xs.any?(Cut.new)", "a union" => "xs | [Cut.new]", "a list" => "xs == [Cut.new]", "delete" => "xs.delete(Cut.new)", "a block by name" => "cut = ->(x) { x.shift }\nxs.each(&cut)", "a symbol" => "xs.each(&:shift)"
}.map { |name, body| ["asked: #{name}", q("xs = [7.5].map { |x| x.divmod(2) }\n#{body}\nxs.last&.first"), "Q.new.run", "Q#run"] } + [
  ["asked: a tuple in a tuple", q("a = { k: 2.5 }.each_with_index.to_a.fetch(0)\na.index(Cut.new)\na[0][0]"), "Q.new.run", "Q#run"], ["asked: a tuple in a tuple, a symbol", q("a = { k: 2.5 }.each_with_index.to_a.fetch(0)\na.first(1).each(&:shift)\na[0][0]"), "Q.new.run", "Q#run"],
  ["asked: a list in a list", q("ys = [\"a b\"].map { |x| x.split }\nys.include?(Grow.new)\nys.last&.last"), "Q.new.run", "Q#run"], ["asked: a list in a list, a symbol", q("ys = [\"a b\", \"c\"].map { |x| x.split }\nys.inject(&:<<)\nys.first&.last"), "Q.new.run", "Q#run"],
  ["asked: a key", q("h = [7.5].to_h { |x| [x.divmod(2), 1] }\nh[Cut.new]\nh.keys.first&.first"), "Q.new.run", "Q#run"], ["asked: a value", q("h = [7.5].to_h { |x| [1, x.divmod(2)] }\nh.key(Cut.new)\nh[1]&.first"), "Q.new.run", "Q#run"]
]

CONTROLS = {
  "a store in an iterator of Ruby" => "xs = \"a b\".split\n\"c d\".split.each { |x| xs << x }\nxs.last", "a tuple asked for a tuple" => "xs = [7.5].map { |x| x.divmod(2) }\nxs.include?([1, 2.5])\nxs.last&.first", "a union with a literal" => "xs = [7.5].map { |x| x.divmod(2) }\nxs | [[1, 2.5]]\nxs.last&.first",
  "a key of the app" => "h = [self].to_h { |x| [x, 7.5.divmod(2)] }\nh[self]&.first", "a read by a symbol" => "xs = [7.5].map { |x| x.divmod(2) }\nxs.map(&:first).first", "a list of lists joined" => "\"a b\".scan(/./).join(\"-\")"
}.map { |name, body| ["control: #{name}", q(body), "Q.new.run", "Q#run"] }

CASES = (BACK + SHARED + ASKED + CONTROLS).freeze
