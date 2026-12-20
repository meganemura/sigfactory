# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A multiple assignment or a destructuring from a value the checker does not see as an array.
CASES = [
  ["MA1 instance variables from a call", "class Q\n  def initialize\n    @a, @b = \"x 1\".split\n  end\n  def get = @b\nend\n", "Q.new.get", "Q#get"],
  ["MA2 splat of a call on the right", "class Q\n  def get\n    a, b = *\"x 1\".split\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA3 nested targets", "class Q\n  def get\n    (a, b), c = [\"x 1\".split, 2]\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA4 rest target", "class Q\n  def get\n    a, *b = \"x 1\".split\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA5 block parameters spread from a pair", "class Q\n  def get = [\"x 1\".split].map { |a, b| b }\nend\n", "Q.new.get", "Q#get"],
  ["MA6 for loop with two variables", "class Q\n  def get\n    r = nil\n    for a, b in [\"x 1\".split]\n      r = b\n    end\n    r\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA7 to_ary of the value", "class P\n  def to_ary = [1, 2]\nend\nclass Q\n  def get\n    a, b = P.new\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA8 argument from a spread local", "class Q\n  def take(x) = @x = x\n  def run\n    a, b = \"x 1\".split\n    take(b)\n  end\n  def get = @x\nend\n", "q = Q.new; q.run; q.get", "Q#get"],
  ["MA9 a value from a hash each pair", "class Q\n  def get\n    r = nil\n    { a: 1 }.each { |k, v| r = v }\n    r\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MA10 masgn from a method returning a tuple-like array", "class Q\n  def pair = [1, \"s\"]\n  def get\n    a, b = pair\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
]
