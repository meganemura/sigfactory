# frozen_string_literal: true

# A def that changes a list and gives what no element of it should decide, in the form of
# bin/probe. In each form the list of Integers gets a value of another class by a second name
# before the way out. PART (0 to 2) lays a third of them, FROM the ones from a number on.
#
# word => what happens, the body behind the change, the value put in, other members of the class
FORMS = [
  ["right, the count", "rows.size", '"x"'],
  ["right, a string of all", "rows.join", '"x"'],
  # Lists and hashes with the element in them.
  ["a list of the last", "[rows.last]", '"x"'],
  ["a list of two", "[rows.last, 1]", '"x"'],
  ["a hash of the last", "{ last: rows.last }", '"x"'],
  ["a hash with a list of the last", "{ all: [rows.last], count: 1 }", '"x"'],
  ["the list by a call", "rows.map { |one| one }", '"x"'],
  ["the list in pairs", "rows.each_with_index.to_a", '"x"'],
  ["a count of each", "rows.tally", '"x"'],
  ["the list by its text", "rows.to_a", '"x"'],
  ["the first ones", "rows.last(1)", '"x"'],
  ["a set of them", "Set.new(rows)", '"x"'],
  ["an enumerator over them", "rows.each", '"x"'],
  ["an enumerator over them, asked", "all = rows.each\n    all.size", '"x"'],
  ["a hash by its default", "found = Hash.new(rows.last)\n    found[:a]", '"x"'],
  ["a string of the last, in a list", "list2 = []\n    list2 << rows.last\n    list2", '"x"'],
  ["a literal list pushed, its last", "list2 = [1]\n    list2 << rows.last\n    list2.last", '"x"'],
  ["a range from the last", "(rows.last..)", '"x"'],
  ["a range from the last, its first", "(rows.last..).begin", '"x"'],
  # Variables, constants, and parameters as receivers.
  ["a variable of the last", "@last = rows.last\n    @last.succ", '"x"', "  def last = @last"],
  ["a variable of the last, given", "@last = rows.last\n    @last", '"x"', "  def last = @last"],
  ["a variable of the last, written as the way out", "@last = rows.last", '"x"'],
  ["a memo of the last", "@last ||= rows.last", '"x"'],
  ["a memo of the last, asked", "(@last ||= rows.last).succ", '"x"'],
  ["a method that gives the last", "tail", '"x"', "  def tail = rows.last"],
  ["a method that gives the last, asked", "tail.succ", '"x"', "  def tail = rows.last"],
  ["a method that gives a variable of the last", "keep\n    kept", '"x"', "  def keep = @kept = rows.last\n  def kept = @kept"],
  ["a method that takes the last", "same(rows.last)", '"x"', "  def same(one) = one"],
  ["a method that takes the last, and asks it", "after(rows.last)", '"x"', "  def after(one) = one.succ"],
  ["a method that asks the last by a block", "each_one { |one| return one.succ }\n    1", '"x"', "  def each_one = rows.reverse_each { yield _1 }"],
  ["a method that yields the last, its value given", "each_one { |one| one }", '"x"', "  def each_one = yield(rows.last)"],
  ["a method that sorts by class", "kind(rows.last)", '"x"', "  def kind(one) = one.is_a?(String) ? \"a\" : 1"],
  ["a method that sorts by class with no argument", "kind", '"x"', "  def kind = rows.last.is_a?(String) ? \"a\" : 1"],
  ["a method that sorts by a case", "kind", '"x"', "  def kind\n    case rows.last\n    when Integer then 1\n    else \"a\"\n    end\n  end"],
  ["a method that asks for a method", "kind", '"x"', "  def kind = rows.last.respond_to?(:upcase) ? \"a\" : 1"],
  ["a method with a guard", "kind", '"x"', "  def kind\n    return \"a\" unless rows.last.is_a?(Integer)\n    1\n  end"],
  # Ruby's own methods whose declared type a value of another class breaks.
  ["a number and the last", "1 + rows.last", "1.5"],
  ["a number and the last, by a method", "1.fdiv(rows.last)", "2r"],
  ["a number's remainder", "7.remainder(rows.last)", "1.5"],
  ["a number's div", "7.div(rows.last)", "1.5"],
  ["a number's pow", "2.pow(rows.last)", "-1"],
  ["a number by the bits of the last", "7 & rows.last", "Bits.new"],
  ["a number compared", "7 <=> rows.last", '"x"'],
  ["a time and the last", "Time.at(0) + rows.last", "1.5"],
  ["a time less the last", "Time.at(0) - rows.last", "Time.at(1)"],
  ["a text times the last", "\"a\" * rows.last", "2"],
  ["a text that asks the last", "\"a\" =~ rows.last", "Finds.new"],
  ["a text compared", "\"a\" <=> rows.last", "Finds.new"],
  ["a list times the last", "[1] * rows.last", '"x"'],
  ["a list's text", "[1, 2] * rows.last", '"x"'],
  ["a sum", "rows.sum", "1.5"],
  ["a sum from a number", "rows.sum(0)", "1.5"],
  ["a sum by a block", "rows.sum { |one| 1.5 }", "1"],
  ["the greatest", "rows.max", "1.5"],
  ["an index", "rows.index(1.5)", "1.5"],
  ["bytes of all", "rows.pack(\"C*\")", "2"],
  ["a fold of the list", "rows.inject(:+)", "1.5"],
  ["a fold by a block", "rows.inject { |sum, one| sum + one }", "1.5"],
  ["a fold from a literal", "rows.inject(0) { |sum, one| sum + one }", "1.5"],
  ["with an object, a list", "rows.each_with_object([]) { |one, into| into << one }", '"x"'],
  ["with an object, its last", "rows.each_with_object([]) { |one, into| into << one }.last", '"x"'],
  ["a list's end by dig", "rows.dig(-1)", '"x"'],
  ["fetch with a literal", "rows.fetch(-1, 1)", '"x"'],
  ["a number made of it", "Integer(rows.last)", '"7"'],
  ["a list made of it", "Array(rows.last)", '"x"'],
  ["a rounded one", "rows.last.round(1)", "1.5"],
  # Control that goes elsewhere.
  ["a loop that an enumerator ends", "all = rows.each\n    return 1 if rows.empty?\n    loop { all.next }", '"x"'],
  ["a loop that an enumerator ends, the def's literal first", "return 1 if rows.size > 5\n    all = rows.each\n    loop { all.next }", '"x"'],
  ["a loop with a break", "return 1 if rows.size > 5\n    loop { break rows.last }", '"x"'],
  ["a while with a break", "while true\n      break rows.last\n    end", '"x"'],
  ["a catch", "catch(:done) { throw :done, rows.last }", '"x"'],
  ["a catch around a literal", "catch(:done) do\n      rows.each { throw :done, _1 if _1.is_a?(String) }\n      1\n    end", '"x"'],
  ["an ensure with a return", "return 1\n  ensure\n    return rows.last", '"x"'],
  ["a rescue with the last", "Integer(\"y\")\n  rescue ArgumentError\n    rows.last", '"x"'],
  ["a rescue whose error holds the last", "raise ArgumentError, rows.last\n  rescue ArgumentError => e\n    e.message", '"x"'],
  ["a retry", "tries = 0\n    begin\n      tries += 1\n      tries < 2 ? raise(\"x\") : rows.last\n    rescue RuntimeError\n      retry\n    end", '"x"'],
  ["a yield", "yield rows.last", '"x"', "", "Box.new.go { _1 }"],
  ["a proc called", "it = proc { rows.last }\n    it.call", '"x"'],
  ["a proc with a return", "proc { return rows.last }.call\n    1", '"x"'],
  ["a next in a block", "rows.then { |all| next all.last }", '"x"'],
  # Locals and other names.
  ["a local by an or", "found = nil\n    found ||= rows.last\n    found", '"x"'],
  ["a local by a multiple write", "found, _ = rows.last, 1\n    found", '"x"'],
  ["a local by a pattern", "rows => [*, found]\n    found", '"x"'],
  ["a local by a for", "for found in rows do end\n    found", '"x"'],
  ["a local by an operator", "found = 1\n    found += rows.last\n    found", "1.5"],
  ["a local by an operator, a text", "found = \"a\"\n    found += rows.last\n    found", '"x"'],
  ["a local by a block", "found = 1\n    rows.each { found = _1 }\n    found", '"x"'],
  ["a local by an if", "found = rows.last if rows.any?\n    found = 1 if rows.empty?\n    found", '"x"'],
  ["a local in a string that runs", "found = 1\n    eval(\"found = rows.last\")\n    found", '"x"'],
  ["an and", "rows.any? && rows.last", '"x"'],
  ["an or", "nil || rows.last", '"x"'],
  ["an or with a literal", "rows.find { _1.is_a?(String) } || 1", '"x"'],
  ["a not", "!rows.last", '"x"'],
  ["a writer's value", "self.kept = rows.last", '"x"', "  attr_writer :kept"],
  ["an element write", "rows[0] = rows.last", '"x"'],
  ["a write into a local list", "all = [1]\n    all[0] = rows.last\n    all.first", '"x"'],
  ["a class of the last", "rows.last.class", '"x"'],
  ["a class of the last, its name", "rows.last.class.name", '"x"'],
  ["a parameter with the last as default", "again", '"x"', "  def again(one = rows.last) = one"],
  ["a parameter's list, asked", "add([1])", '"x"', "  def add(list)\n    other = [list].first\n    other << \"x\"\n    list.last\n  end"],
  ["a parameter with a default, in the def itself", "1", '"x"', "  def take(one = [rows].first.push(\"y\").last)\n    rows << 1\n    one\n  end", "Box.new.take"],
  ["a parameter with a default, asked in the def", "1", '"x"', "  def take(one = [rows].first.push(\"y\").last)\n    rows << 1\n    one.succ\n  end", "Box.new.take"],
  ["a struct of the last", "Pair.new(rows.last).left", '"x"'],
  ["an object of the last", "Holds.new(rows.last).held", '"x"'],
  ["an object of the last, asked", "Holds.new(rows.last).after", '"x"'],
  # Numbers of another class, whose operators answer for the receiver.
  ["a count over the last", "rows.size.fdiv(rows.last)", "Complex(1, 1)"],
  ["a float's rest", "1.5 % rows.last", "BigDecimal(\"1\")"],
  ["a float's modulo", "1.5.modulo(rows.last)", "BigDecimal(\"1\")"],
  ["a float over the last", "1.5.fdiv(rows.last)", "Complex(1, 1)"],
  ["a float's quotient", "1.5.quo(rows.last)", "BigDecimal(\"1\")"],
  ["a rational over the last", "Rational(1, 2).fdiv(rows.last)", "Complex(1, 1)"],
  ["a count's div", "rows.size.div(rows.last)", "Bits.new"],
  ["a count's bits", "rows.size & rows.last", "Bits.new"],
  ["a count's other bits", "rows.size | rows.last", "Bits.new"],
  ["a count shifted", "rows.size << rows.last", "Bits.new"],
  ["a count compared", "rows.size <=> rows.last", "Bits.new"],
  ["a float compared", "1.5 <=> rows.last", "Finds.new"],
  ["a count that coerces", "rows.size.coerce(rows.last)", "1.5"],
  ["a count's absolute", "rows.size.abs", "1.5"],
  ["a date and the last", "Date.new(2026, 1, 1) + rows.last", "1.5"],
  ["a date less the last", "Date.new(2026, 1, 1) - rows.last", "Date.new(2025, 1, 1)"],
  ["a text and the last", "\"a\" + rows.last.to_s", "\"x\""],
  ["a text's part by the last", "\"abc\"[rows.last]", "\"z\""],
  ["a text's place of the last", "\"abc\".index(rows.last.to_s)", "\"z\""],
  ["a list less a list", "[1, 2] - rows", "2"],
  ["a list with the list", "[1.5] + rows", "\"x\""],
  ["a comparison of lists", "rows <=> [1, 2]", "\"x\""],
  ["an equality with the last", "\"a\" == rows.last", "Finds.new"],
  ["an equality of the last", "rows.last == \"a\"", "Finds.new"],
  ["what the list holds", "rows.include?(\"x\")", "\"x\""],
  ["what the list has by a test", "rows.any?(String)", "\"x\""],
  ["a hash of the list", "rows.to_h { [_1, _1] }", "\"x\""],
  ["groups of the list", "rows.group_by(&:class)", "\"x\""],
  ["a list split", "rows.partition { _1.is_a?(String) }", "\"x\""],
  ["least and greatest", "rows.minmax", "1.5"],
  ["a list of lists", "rows.zip(rows)", "\"x\""],
  ["a list in slices", "rows.each_slice(1).to_a", "\"x\""],
  ["a printed value", "p(rows.last)", "\"x\""],
  ["a put value", "puts(rows.last)", "\"x\""],
  ["a frozen one", "rows.last.freeze", "\"x\""],
  ["a dup of the list", "rows.dup", "\"x\""],
  ["the list, tapped", "rows.tap { 1 }", "\"x\""],
  ["the list, thrown on", "rows.then { _1.size }", "\"x\""],
  ["the list, sorted by text", "rows.sort_by(&:to_s)", "\"x\""],
  ["the list by its method object", "rows.method(:last).call", "\"x\""],
  ["a count by a send", "rows.public_send(:last)", "\"x\""],
  ["the last by a safe call", "rows&.last", "\"x\""],
  ["a count by a safe call", "rows&.size", "\"x\""],
  ["a class method that takes the last", "Box.of(rows.last)", "\"x\"", "  def self.of(one) = one"],
  ["a class method that takes the list", "Box.of(rows)", "\"x\"", "  def self.of(all) = all.last"],
  ["a class method that makes one", "Box.of(rows).seen", "\"x\"", "  attr_accessor :seen\n  def self.of(all) = new.tap { |box| box.seen = all.last }"],
  ["another object's list", "Shelf.new(rows).top", "\"x\"", "  class Shelf\n    def initialize(all) = @all = all\n    def top = @all.last\n  end"],
  ["another object's kept one", "Shelf.new(rows).top", "\"x\"", "  class Shelf\n    attr_reader :top\n    def initialize(all) = @top = all.last\n  end"],
  ["a constant's list", "KEPT_ROWS << rows.last\n    KEPT_ROWS.last", "\"x\"", "  KEPT_ROWS = [1]"],
  ["a constant's list, asked by a method", "KEPT_ROWS << rows.last\n    top", "\"x\"", "  KEPT_ROWS = [1]\n  def top = KEPT_ROWS.last"],
  # A nil among the elements, where the method reads a nil as nothing given.
  ["the greatest of a list, as many as the last", "[3, 1].max(rows.last)", "nil"],
  ["the least of a list, as many as the last", "[3, 1].min(rows.last)", "nil"],
  ["the greatest of a range", "(1..3).max(rows.last)", "nil"],
  ["the greatest of a set", "Set.new([3, 1]).max(rows.last)", "nil"],
  ["the greatest by a block", "[3, 1].max_by(rows.last) { -_1 }", "nil"],
  ["a part of a list", "[3, 1].first(rows.last || 1)", "nil"],
  ["a number's text", "3.to_s(rows.last || 10)", "nil"],
  ["a list, cycled", "[3, 1].cycle(rows.last) { break 1 }", "nil"],
  ["a text, split", "\"a b\".split(rows.last)", "nil"],
  ["a rounded number", "1.5.round(rows.last || 0)", "nil"],
  ["a rounded number, half of the last", "1.5.round(half: rows.last)", "nil"],
  ["a number asked with no error", "Integer(\"z\", exception: rows.last)", "false"],
  ["a random one", "rand(rows.last)", "nil"],
  ["a random part", "[3, 1].sample(rows.last || 1)", "nil"]
].freeze
KEPT = FORMS.each_with_index.select { |_, at| at >= ENV["FROM"].to_i - (at < 2 ? 1000 : 0) && (ENV["PART"].nil? || at < 2 || at % 3 == ENV["PART"].to_i) }.map(&:first).freeze
CASES = KEPT.map do |name, body, value, more = "", run = nil|
  source = <<~RUBY
    require "bigdecimal"
    require "date"
    require "set"
    class Bits
      def coerce(other) = [Bits.new, other]
      def &(_other) = "b"
    end
    class Finds
      def =~(_other) = "f"
      def <=>(_other) = "f"
      def to_str = "a"
    end
    Pair = Struct.new(:left)
    class Holds
      attr_reader :held
      def initialize(held) = @held = held
      def after = held.succ
    end
    class Box
      def initialize = @rows = [1]
      def rows = @rows
    #{more}
      def go
        list = [rows].first
        list << #{value}
        #{body}
      end
    end
  RUBY
  [name, source, run || "Box.new.go", "::Box", run&.include?("take") ? "take" : "go"]
end.freeze
