# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Run with --env SIGFACTORY_GENERIC_TAIL=1: the tail's block calls a method whose name the rule may take for its local.
M = "  def %s = \"s\"\n"
CASES = %w[v w x y z u].map do |n|
  ["GN#{n} a method #{n} called in the tail block", "class Q\n#{format(M, n)}  def get\n    1.then { #{n} }\n  end\nend\n", "Q.new.get", "Q#get"]
end + [
  ["GNx a vcall in a nested block", "class Q\n  def v = \"s\"\n  def w = \"s\"\n  def get\n    1.then { [1].map { v + w }.first }\n  end\nend\n", "Q.new.get", "Q#get"]
]
