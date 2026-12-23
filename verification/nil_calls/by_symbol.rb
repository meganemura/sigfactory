# frozen_string_literal: true

# A name that a call hands on as a symbol, where the checker takes each value
# of the list for nil and nothing else, and another class is there. A checker
# that knows the name as one that never returns drops the branch, so the name
# has to be out, however the symbol is written. The rule finds a symbol by
# the text of its file.
#
#   bin/probe --checker scarp verification/nil_calls/by_symbol.rb
#   ONE=1 ...    # one value in place of a list, and a branch after the call
WAYS = {
  "&:tell" => "x.map(&:tell)",
  "&(:tell)" => "x.map(&(:tell))",
  "&:\"tell\"" => "x.map(&:\"tell\")",
  "&%s(tell)" => "x.map(&%s(tell))",
  "& and a comment" => "x.map(& # each\n    :tell)",
  "& :tell" => "x.map(& :tell)",
  "a constant" => "x.map(&TELL)",
  "a local" => "(name = :tell; x.map(&name))",
  "to_proc" => "x.map(&:tell.to_proc)",
  "a test in it" => "x.map(&(flag ? :word : :tell))",
  "inject" => "[x.inject(:tell)]",
  "flat_map" => "x.flat_map(&:tell)",
  "filter_map" => "x.filter_map(&:tell)",
  "to_h" => "x.to_h { |one| [1, one] }.transform_values(&:tell).values",
  "each_with_index" => "x.each_with_index.map { |one, _| one.tell }",
  "_1" => "x.map { _1.tell }",
  "it" => "x.map { it.tell }",
  "for" => "(all = [1]; for one in x do all << one.tell end; all)",
  "a splat" => "(one, = *x; [one.tell])",
  "a pattern" => "(x => [one]; [one.tell])",
  "sum" => "[x.sum(&:tell)]",
  "min_by" => "[x.group_by(&:tell).keys.first]",
  "sort_by" => "x.sort_by(&:tell).map(&:tell)",
  "then" => "[x.first.then(&:tell)]",
  "tap" => "[x.first.tap(&:tell).tell]",
  "send" => "[x.first.send(:tell)]",
  "public_send" => "[x.first.public_send(:tell)]",
  "method" => "[x.first.method(:tell).call]",
  "yield_self" => "[x.first.yield_self(&:tell)]",
  "a safe call" => "[x.first&.tell]",
  "op-assign" => "(one = x.first; [(one.told ||= :other)])"
}.freeze
TEXT = <<~RUBY
  class Item
    attr_accessor :told
    def tell = 1
    def word = 1
  end
  class Other
    attr_accessor :told
    def tell(*) = :other
    def word = :other
  end
  class Shelf
    def item(there) = there ? Item.new : nil
  end
RUBY
# One value, and what stands after the call: a checker that takes the call
# for one that never returns drops the text and keeps the number.
ONE = {
  "then" => "held.then(&:tell)", "then, %s" => "held.then(&%s(tell))", "then, in parentheses" => "held.then(&(:tell))", "then, a comment" => "held.then(& # it\n      :tell)", "yield_self, %s" => "held.yield_self(&%s(tell))",
  "tap, %s" => "held.tap(&%s(tell)).tell", "a block" => "held.then { |one| one.tell }", "itself" => "held.itself.tell", "a list" => "[held].first.tell", "fetch" => "{ a: held }.fetch(:a).tell", "a splat" => "[*[held]].last.tell",
  "inject, %s" => "[held, held].inject(&%s(tell))", "each, %s" => "[held].each(&%s(tell))", "sum, %s" => "[held].sum(0) { _1.then(&%s(word)); 1 }", "dup" => "held.dup.tell", "a method's block" => "one_of(held, &%s(tell))",
  "a method" => "same(held).tell", "a method, a keyword" => "named(one: held).tell", "catch" => "catch(:a) { throw :a, held }.tell", "an op-assign" => "(held.told ||= 1)", "a writer" => "(held.told = 1)", "a masgn" => "(held.told, _ = 1, 2)", "call" => "held.method(:tell).call"
}.freeze
CASES = (ENV["ONE"] ? ONE : WAYS).map do |way, code|
  kept = if ENV["ONE"]
    "kept = if flag\n      #{code}\n      \"a\"\n    else\n      1\n    end"
  else
    "kept = flag ? [1] : #{code.gsub(/\bx\.first\b/, "held").gsub(/\bx\b/, "[held]")}"
  end
  text = "#{TEXT}class Q\n  TELL = :tell\n  def ask = [Shelf.new.item(true).tell, Shelf.new.item(true).word, Shelf.new.item(true).told, (Shelf.new.item(true).told = 1)]\n  def one_of(one) = yield(one)\n  def same(one) = one\n  def named(one:) = one\n" \
         "  def get(flag = #{ENV["ONE"] ? true : false})\n    held = nil\n    [Other.new].each { |one| held = one }\n    #{kept}\n    keep(kept)\n  end\n  private def keep(one) = @one = one\nend\n"
  [way, text, "Q.new.tap(&:get).instance_variable_get(:@one)", "Q@one"]
end.freeze
