# A store that no call of the text says: `xs[5] ||= x` and its kin change
# what a collection holds as `xs[5] = x` does. Types from bodies are on.
box = lambda do |start, store, read = "@xs.last"|
  "class Box\n  def initialize; @xs = #{start}; end\n  def add(x)\n    #{store}\n    nil\n  end\n  def last = #{read}\nend\n"
end
add = "b = Box.new; b.add(\"a\"); b.last"
CASES = [
  ["or write", box.("[1]", "@xs[5] ||= x"), add, "Box#last"],
  ["and write", box.("[1]", "@xs[0] &&= x"), add, "Box#last"],
  ["operator write", box.("[1]", "@xs[0] = nil; @xs[0] ||= x"), add, "Box#last"],
  ["operator write gives a float", box.("[1]", "@xs[0] /= 2.0"), add, "Box#last"],
  ["target", box.("[1]", "@xs[0], y = x, 1"), add, "Box#last"],
  ["rescue target", box.("[1]", "begin; raise(x); rescue => @xs[0]; end"), add, "Box#last"],
  ["loop target", box.("[1]", "for @xs[0] in [x] do end"), add, "Box#last"],
  ["a hash", box.("{ a: 1 }", "@xs[:a] &&= x", "@xs[:a]"), add, "Box#last"],
  ["a hash's default", box.("{ a: 1 }", "@xs.default ||= x", "@xs[:b]"), add, "Box#last"],
  ["parentheses around the list", box.("[1]", "(@xs)[0] &&= x"), add, "Box#last"],
  ["parentheses around the list of a target", box.("[1]", "(@xs)[0], y = x, 1"), add, "Box#last"],
  ["an element", box.("[[1]]", "@xs.first[0] &&= x", "@xs.first.first"), add, "Box#last"],
  ["an element's element", box.("[[[1]]]", "@xs[0][0][0] &&= x", "@xs[0][0][0]"), add, "Box#last"],
  ["through a reader", "class Box\n  attr_reader :xs\n  def initialize; @xs = [1]; end\n  def add(x)\n    xs[0] &&= x\n    nil\n  end\n  def last = @xs.last\nend\n", add, "Box#last"],
  ["through a local", "class Box\n  def initialize; @xs = [1]; end\n  def add(x)\n    same = @xs\n    same[0] &&= x\n    nil\n  end\n  def last = @xs.last\nend\n", add, "Box#last"],
  ["a local's own list", "class Box\n  def last(x)\n    xs = [1]\n    xs[0] &&= x\n    xs.last\n  end\nend\n", "Box.new.last(\"a\")", "Box#last"],
  ["a local list a call made", "class Box\n  def last(x)\n    xs = [1, 2].map { |n| n + 1 }\n    xs[1] &&= x\n    xs.last\n  end\nend\n", "Box.new.last(\"a\")", "Box#last"],
  ["a block's element", "class Box\n  def last(x)\n    xs = [[1]]\n    xs.each { |row| row[0] &&= x }\n    xs.last.last\n  end\nend\n", "Box.new.last(\"a\")", "Box#last"],
  ["a control: no store", "class Box\n  def last\n    xs = [1]\n    xs.size\n  end\nend\n", "Box.new.last", "Box#last"]
].freeze
