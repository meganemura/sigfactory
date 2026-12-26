# A local written in a block, a loop, or a rescue keeps the type of its
# first write in the checker. A def that names it can still give a sure
# value, where every exit stands apart from it. The wrong type goes on
# through what stands beside the local: a block's parameter, a write on a
# branch the checker takes for dead, an arm of a case it leaves out.
# [name, source, run-time expression]
w = ->(body, extra = "") { "class Q\n#{extra}  def get(on = true)\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
s = "x = 1\n[1].each { x = \"s\" }\n"
n = "x = nil\n[1].each { x = 5 }\n"
CASES = [
  ["dead branch by nil", w.("x = nil\n[1].each { x = \"s\" }\nif x\n  :found\nelse\n  1\nend"), "Q.new.get"],
  ["dead branch by return", w.("x = nil\n[1].each { x = \"s\" }\nreturn \"early\" if x\n1"), "Q.new.get"],
  ["dead unless", w.("x = 1\n[1].each { x = nil }\nunless x\n  return \"none\"\nend\n1"), "Q.new.get"],
  ["case class", w.("#{s}case x\nwhen String then \"str\"\nelse 1\nend"), "Q.new.get"],
  ["block param return", w.("#{s}[x].each { |y| return y }\n1"), "Q.new.get"],
  ["it return", w.("#{s}[x].each { return it }\n1"), "Q.new.get"],
  ["block param to local", w.("#{s}y = 2\n[x].each { |z| y = z }\ny"), "Q.new.get"],
  ["multi copy", w.("#{s}y, z = x, 2\ny"), "Q.new.get"],
  ["dead write", w.("x = nil\n[1].each { x = 5 }\ny = 1\nif x\n  y = \"a\"\nend\ny"), "Q.new.get"],
  ["dead write case", w.("#{s}y = 1\ny = \"b\" if x.is_a?(String)\ny"), "Q.new.get"],
  ["tap", w.("#{s}x.tap { |y| return y }\n2"), "Q.new.get"],
  ["default", w.("#{s}[1].each { |a, y = x| return y }\n2"), "Q.new.get"],
  ["nested dead", w.("x = nil\n[1].each { x = 5 }\nif on\n  if x\n    \"deep\"\n  else\n    1\n  end\nelse\n  2\nend"), "Q.new.get"],
  ["loose multi", w.("x = 1\nx, z = pair\nif x.nil?\n  \"nil\"\nelse\n  1\nend", "  def pair = [nil, 2]\n\n"), "Q.new.get"],
  ["write after return unless", w.("#{n}y = 1\nreturn :none unless x\ny = \"s\"\ny"), "Q.new.get"],
  ["write after raise unless", w.("#{n}y = 1\nraise \"no\" unless x\ny = \"s\"\ny"), "Q.new.get"],
  ["ivar after exit", w.("#{n}@y = 1\nreturn 0 unless x\n@y = \"s\"\n@y"), "Q.new.get"],
  ["loop value after break", w.("#{n}while on\n  return 1 unless x\n  return \"s\"\nend"), "Q.new.get"],
  ["test through a pure call", w.("#{n}if same?(x)\n  \"s\"\nelse\n  1\nend", "  def same?(v) = !v.nil?\n\n"), "Q.new.get"],
  ["ivar equal to it", "class Q\n  def initialize = @v = nil\n  def fill = @v = 5\n  def get\n    x = nil\n    [1].each { x = 5 }\n    return 1 unless @v == x\n    @v\n  end\nend\n", "q = Q.new; q.fill; q.get"],
  ["case ivar", "class Q\n  def initialize = @v = 3\n  def fill = @v = \"s\"\n  def get\n    x = Integer\n    [1].each { x = String }\n    case @v\n    when x then nil\n    end\n    @v\n  end\nend\n", "q = Q.new; q.fill; q.get"],
  ["begin else", w.("#{n}begin\n  1\nrescue\n  2\nelse\n  x ? \"s\" : 3\nend"), "Q.new.get"],
  ["redo of rescue", w.("x = nil\nbegin\n  raise \"a\" unless x\n  \"s\"\nrescue\n  x = 5\n  retry\nend"), "Q.new.get"],
  ["y in dead statement then exit in block", w.("#{n}y = 1\nreturn 0 unless x\n[2].each { y = \"s\" }\ny"), "Q.new.get"],
  ["ivar write after exit read elsewhere", "class Q\n  def initialize = @k = 1\n  def fill\n    x = nil\n    [1].each { x = 5 }\n    return 1 unless x\n    @k = \"s\"\n    2\n  end\n  def get = @k\nend\n", "q = Q.new; q.fill; q.get"]
].freeze
