# What a method does when its caller hands it something, and what a call that seems never to return does to the rest.
[
  ["control block", "class Q\n  def get\n    yield\n    1\n  end\nend", "Q.new.get { 2 }"],
  ["block_given? of the method asked", "class Q\n  def get\n    return yield if block_given?\n    1\n  end\nend", "Q.new.get { 's' }"],
  ["&block of the method asked", "class Q\n  def get(&b) = b ? b.call : 1\nend", "Q.new.get { 's' }"],
  ["&block handed on", "class Q\n  def run = block_given? ? yield : 1\n  def get(&) = run(&)\nend", "Q.new.get { 's' }"],
  ["a block writes the variable", "class Q\n  def run\n    @x = block_given? ? yield : 1\n  end\n  def get = @x\nend", "Q.new.tap { |q| q.run { 's' } }.get"],
  ["a parameter with a default", "class Q\n  def get(a = 1) = a\nend", "Q.new.get('s')"],
  ["a loop that only throw ends", "class Q\n  def spin\n    i = 0\n    loop do\n      i += 1\n      throw :done if i > 2\n    end\n  end\n  def get\n    catch(:done) { spin }\n    's'\n  end\nend", "Q.new.get"],
  ["a loop with an enumerator, then more", "class Q\n  def get(c = true)\n    e = [1].each\n    if c\n      loop { e.next }\n      return 1\n    end\n    's'\n  end\nend", "Q.new.get"],
  ["a loop that ends in a method called", "class Q\n  def drain(e) = loop { e.next }\n  def get(c = true)\n    if c\n      r = drain([1].each)\n      return 1\n    end\n    's'\n  end\nend", "Q.new.get"],
  ["first of a list a method fills, then more", "class Q\n  def fill(l) = l.push(1)\n  def get(c = true)\n    x = []\n    fill(x)\n    if c\n      r = x.fetch(0)\n      return 1\n    end\n    's'\n  end\nend", "Q.new.get"],
  ["a method abstract above, defined below", "class A\n  def kind = raise(NotImplementedError)\n  def get(c = true)\n    if c\n      r = kind\n      return 1\n    end\n    's'\n  end\nend\nclass B < A\n  def kind = 2\nend", "B.new.get", "A#get"],
  ["abstract above, defined on one object", "class A\n  def kind = raise(NotImplementedError)\n  def get(c = true)\n    if c\n      r = kind\n      return 1\n    end\n    's'\n  end\nend", "A.new.tap { |a| def a.kind = 2 }.get", "A#get"],
  ["a class method abstract above", "class A\n  def self.kind = raise(NotImplementedError)\n  def self.get(c = true)\n    if c\n      r = kind\n      return 1\n    end\n    's'\n  end\nend\nclass B < A\n  def self.kind = 2\nend", "B.get", "A.get"],
  ["nil gets a method", "class NilClass\n  def total = 1\nend\nclass Q\n  def get(c = true)\n    x = nil\n    if c\n      r = x.total\n      return 1\n    end\n    's'\n  end\nend", "Q.new.get"],
  ["raise rescued by the caller's own test", "class Q\n  def raise(*) = nil\n  def get(c = true)\n    if c\n      raise 'a'\n      return 1\n    end\n    's'\n  end\nend", "Q.new.get"],
]
