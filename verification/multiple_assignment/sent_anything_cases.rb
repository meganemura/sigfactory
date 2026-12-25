# A writer that a send makes where the text gives neither the class nor the name.
w = ->(way, get = "def get = @x") { "class Q\n  def initialize = @x = 1\n  #{get}\nend\nclass Go\n  def go\n    q = Q.new\n    #{way}\n    q.x = \"s\"\n    q.get\n  end\nend\n" }
three = "[[Q, :attr_writer, :x]].each { |k, m, n| k.send(m, n) }"
two = "[[Q, :attr_writer, :x]].each { |k, *r| k.send(*r) }"
CASES = [
  ["three values", w[three], "Go.new.go", "Q#get"], ["three values, the variable", w[three], "Go.new.go", "Q@x"],
  ["a splat", w[two], "Go.new.go", "Q#get"], ["a splat, the variable", w[two], "Go.new.go", "Q@x"],
  ["three values, public_send, the variable", w[three.sub("send", "public_send")], "Go.new.go", "Q@x"],
  ["a reader, the variable", w[three, "attr_reader :x\n  def get = x"], "Go.new.go", "Q@x"], ["a reader", w[three, "attr_reader :x\n  def get = x"], "Go.new.go", "Q#x"],
  ["a memo", w[three, "def get = (@y ||= @x)"], "Go.new.go", "Q@y"],
  ["the pair, the variable", w["[[Q, :attr_writer]].each { |k, m| k.send(m, :x) }"], "Go.new.go", "Q@x"],
  ["the pair", w["[[Q, :attr_writer]].each { |k, m| k.send(m, :x) }"], "Go.new.go", "Q#get"],
  ["a control", w["1"].sub("    q.x = \"s\"\n", ""), "Go.new.go", "Q@x"]
].freeze
