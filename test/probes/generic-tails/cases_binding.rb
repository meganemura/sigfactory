# The checker-only local must not replace an implicit method call.
HEAD = "class Q\n  def v = 1\n  def take(v:) = v\n  def get\n"
CASES = [
  ["GB1 omitted keyword reads a method", "#{HEAD}    [1].map { take(v:) }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GB2 adjacent inequality reads a method", "#{HEAD}    [1].map { v!=1 }\n  end\nend\n", "Q.new.get", "Q#get"],
  ["GB3 block can observe the fresh local", "#{HEAD}    [1].map { local_variables.empty? }\n  end\nend\n", "Q.new.get", "Q#get"]
].freeze
