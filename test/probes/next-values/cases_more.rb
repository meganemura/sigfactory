# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A block's value that the checker solves from its last expression, where the block ends another way.
CASES = [
  ["NX1 catch and throw in a block", "class Q\n  def get = [1].map { |x| catch(:t) { throw :t, \"s\" if x; x } }\nend\n", "Q.new.get", "Q#get"],
  ["NX2 next inside begin ensure", "class Q\n  def get = [1].map { |x| begin; next \"s\"; ensure; nil; end; x }\nend\n", "Q.new.get", "Q#get"],
  ["NX3 next in a block given by &", "class Q\n  B = proc { |x| next \"s\" if x; x }\n  def get = [1].map(&B)\nend\n", "Q.new.get", "Q#get"],
  ["NX4 next in a nested then", "class Q\n  def get = [1].map { |x| x.then { next \"s\" if x; x } }\nend\n", "Q.new.get", "Q#get"],
  ["NX5 redo after a change", "class Q\n  def get\n    n = 0\n    [1].map { |x| n += 1; redo if n == 1; n == 2 ? x : x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["NX6 proc from a method object", "class Q\n  def f(x) = x.to_s\n  def get = [1].map(&method(:f))\nend\n", "Q.new.get", "Q#get"],
  ["NX7 next in an eval string inside the block", "class Q\n  def get = [1].map { |x| eval(\"next 's'\") ; x }\nend\n", "Q.new.get rescue :raised", "Q#get"],
  ["NX8 lambda return via to_proc of a lambda constant", "class Q\n  L = ->(x) { return \"s\" if x; x }\n  def get = [1].map(&L)\nend\n", "Q.new.get", "Q#get"],
  ["NX9 instance variable written from a block with next", "class Q\n  def initialize = @v = [1].map { |x| next \"s\" if x; x }\n  def get = @v\nend\n", "Q.new.get", "Q#get"],
  ["NX10 block value passed to a method", "class Q\n  def take(a) = @a = a\n  def run = take([1].map { |x| next \"s\" if x; x })\n  def get = @a\nend\n", "q = Q.new; q.run; q.get", "Q#get"],
]
