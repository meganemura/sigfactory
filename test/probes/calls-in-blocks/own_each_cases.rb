# frozen_string_literal: true

# Enumerable's iterators run the receiver's own `each` and give it what their
# block ends with. An `each` of a subclass may keep the list and change it, and
# the checker may know the object as an Array or a Hash alone.
run = ->(call, given = "") { "class Q\n  def run#{given}\n    rows = Array.new(1) { 1 }\n    #{call}\n    rows.last\n  end\nend\n" }
below = ->(name, body = "yield(1).push(\"s\")") { "class W < #{name}\n  def each\n    #{body}\n    self\n  end\nend\n" }
CASES = [
  ["a class below Hash", below.("Hash", "super { |pair| yield(pair).push(\"s\") }") + run.("W.new.merge({ 1 => 2 }).each_with_index { rows << 2 }"), "Q.new.run", "Q#run"],
  *%w[each_with_index each_with_object([]) each_entry each_slice(1) each_cons(1) reverse_each cycle(1)].map do |name|
    ["a class below Array, #{name}", below.("Array") + run.("any.#{name} { rows << 2 } if any.is_a?(Array)", "(any)"), "Q.new.run(W.new([1]))", "Q#run"]
  end,
  ["each by an alias", "class W < Array\n  def every = (yield(1).push(\"s\"); self)\n  alias each every\nend\n" + run.("any.each_with_index { rows << 2 } if any.is_a?(Array)", "(any)"), "Q.new.run(W.new([1]))", "Q#run"],
  ["each by define_method", "class W < Array\n  define_method(:each) { |&block| block.call(1).push(\"s\"); self }\nend\n" + run.("any.each_with_index { rows << 2 } if any.is_a?(Array)", "(any)"), "Q.new.run(W.new([1]))", "Q#run"],
  ["control, no each of the code", run.("[1].each_with_index { rows << 2 }"), "Q.new.run", "Q#run"],
  ["control, an iterator that runs no each", below.("Array") + run.("2.times { rows << 2 }"), "Q.new.run", "Q#run"]
].freeze
