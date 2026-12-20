# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Multiple assignments to instance variables and nested targets from a value the checker does not see as an array.
P = "class P\n  def to_ary = [1, \"s\"]\nend\n"
CASES = [
  ["MB1 instance variables from to_ary", "#{P}class Q\n  def initialize\n    @a, @b = P.new\n  end\n  def get = @b\nend\n", "Q.new.get", "Q#get"],
  ["MB2 nested target from to_ary", "#{P}class Q\n  def get\n    (a, b), c = [P.new, 2]\n    b\n  end\nend\n", "Q.new.get", "Q#get"],
  ["MB3 instance variables from a hash", "class Q\n  def initialize\n    @a, @b = { k: 1 }.first\n  end\n  def get = @b\nend\n", "Q.new.get", "Q#get"],
  ["MB4 attribute writer targets", "class Q\n  attr_accessor :x, :y\n  def initialize\n    self.x, self.y = { k: 1 }.first\n  end\n  def get = y\nend\n", "Q.new.get", "Q#get"],
  ["MB5 index targets", "class Q\n  def initialize\n    @h = {}\n    @h[:a], @h[:b] = { k: 1 }.first\n  end\n  def get = @h\nend\n", "Q.new.get", "Q#get"],
]
