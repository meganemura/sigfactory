# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Run with --env SIGFACTORY_GENERIC_TAIL=1: a block at the end of a def that ends the def or the
# block another way than by its last expression.
CASES = [
  ["GX1 return in the block", "class Q\n  def get(c = true)\n    1.then { |x| return \"s\" if c; x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX2 return in a nested block", "class Q\n  def get(c = true)\n    1.then { |x| [x].each { return \"s\" if c }; x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX3 redo in the block", "class Q\n  def get\n    n = 0\n    [1].map { |x| n += 1; redo if n == 1; x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX4 a proc's next through a local block", "class Q\n  def get(c = true)\n    1.then { |x| pr = proc { next \"s\" }; c ? pr.call : x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX5 throw caught around the call in the def", "class Q\n  def get\n    catch(:t) { 1.then { throw :t, \"s\" } }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX6 a local named like the write in an eval", "class Q\n  def get\n    1.then { |x| eval(\"v = 's'\"); x }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX7 an instance_exec block whose self differs", "class Q\n  def get\n    1.instance_exec { self.to_s }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX8 tap returns its receiver", "class Q\n  def get\n    1.tap { \"s\" }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX9 return in a lambda body is local", "class Q\n  def get\n    1.then { ->(y) { return \"s\" }.call(0) }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GX10 heredoc in the tail", "class Q\n  def get\n    1.then { <<~S }\n      s\n    S\n  end\nend\n", "Q.new.get", "Q#get"],
]
