# frozen_string_literal: true

# A list that changes keeps its class, and nothing that reads an element of it keeps a type.
CASES = [
  ["the class stays", "class Q\n  def go(f = false)\n    x = [1]\n    x << \"a\"\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["the size stays", "class Q\n  def go(f = false)\n    x = [1]\n    x << \"a\"\n    x.size\n  end\nend\n", "Q.new.go", "Q#go"],
  ["an element goes", "class Q\n  def go(f = false)\n    x = [1]\n    x << \"a\"\n    x.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a write that may not run", "class Q\n  def go(f = false)\n    if f\n      x = [1]\n      x << \"a\"\n    end\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a write that raised", "class Q\n  def go(f = false)\n    begin\n      raise unless f\n      x = [1]\n      x << \"a\"\n    rescue\n      1\n    end\n    x\n  end\nend\n", "Q.new.go", "Q#go"],
  ["the value of a write", "class Q\n  def go(f = false)\n    (x = [1]).each { x << \"a\" if x.size < 2 }.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["the value of a write, tap", "class Q\n  def go(f = false)\n    (x = [1]).tap { x << \"a\" }.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a write in a list", "class Q\n  def go(f = false)\n    [x = [1], x << \"a\"].first.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a block's own name", "class Q\n  def go(f = false)\n    [[1]].map { |x| x << \"a\" }.first.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["it", "class Q\n  def go(f = false)\n    [[1]].each { it << \"a\" }.first.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["an enumerator", "class Q\n  def go(f = false)\n    e = [1].each\n    x = e.each { 1 }\n    x[0] = \"a\"\n    e.next\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a double splat", "class Q\n  def go(f = false)\n    x = { a: 1 }\n    x[:a] = \"a\"\n    { b: 1, **x }[:a]\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a default", "class Q\n  def go(f = false)\n    x = [1]\n    x[0] = \"a\"\n    (x || [2]).first\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a class below a filled one", {"probe.rb" => "require_relative 'ids'\nclass Q\n  def go(f = false)\n    x = Ids.new([1])\n    y = x\n    y << \"a\"\n    x.last\n  end\nend\n", "ids.rb" => "class Ids < Array\nend\n", "sig/ids.rbs" => "class Ids < ::Array[::Integer]\nend\n"}, "Q.new.go", "Q#go"],
  ["a list in a list", "class Q\n  def go(f = false)\n    x = [1].dup\n    y = [(z = x).each_with_index { 1 }].map { |v| v }.first\n    [1].each { (z = y).map! { 2.5 } }\n    x.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a default in a list", "class Q\n  def go(f = false)\n    x = [3, 1].sort\n    y = [(x || [4])].each_slice(1).first.last\n    [1].each { y.fill { 2.5 } }\n    x.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a default in an argument", "class Q\n  def go(f = false)\n    x = [1]\n    y = x\n    1.times { Array((x || [4]))[5] ||= 2.5 }\n    x.fetch(-1)\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a condition as a target", "class Q\n  def go(f = false)\n    x = [1].map { _1 + 1 }\n    (f ? x.then { _1 } : x.each_with_index { 1 })[0], q = nil, 1\n    x.each_with_index.to_a.last\n  end\nend\n", "Q.new.go", "Q#go"],
  ["a variable", "class Q\n  def initialize = @x = [1]\n  def add(v) = @x << v\n  def go = @x\nend\n", "q = Q.new; q.add('a'); q.go", "Q#go"],
  ["another variable of the def", "class Q\n  def initialize\n    @name = \"a b\"\n    @words = [\"a\"]\n  end\n  def listed\n    words = @words\n    words << 1\n    words.last\n  end\n  def go = @name\nend\n", "Q.new.go", "Q#go"],
  # Some call is made on a String or a list, and a text that a call takes and
  # that `<<` changes is still a text.
  ["a text beside a list", "class Q\n  def size(f = false) = (f ? \"a\" : [1]).size\n  def id = \"a\".upcase\n  def go = [\"b\", id].join(\".\") << \"@\" << \"c\"\nend\n", "Q.new.go", "Q#go"],
  # A list of a class of its own beside a plain one: only the union shows that
  # the class is a list, and what `<<` puts in it changes its elements.
  ["a class of its own beside a list", { "src.rb" => "class Ids < Array\nend\nclass Src\n  def ids = @ids ||= Ids.new([1])\n  def first_of(f = false) = (f ? ids : [1]).first\nend\n", "sig/src.rbs" => "class Ids < ::Array[::Integer]\nend\nclass Src\n  def ids: () -> Ids\nend\n", "probe.rb" => "require_relative \"src\"\nclass Q\n  def go(f = false)\n    x = Src.new.ids\n    y = f ? x : [1]\n    y.size\n    x << \"a\"\n    x.last\n  end\nend\n" }, "Q.new.go", "Q#go"],
].freeze
