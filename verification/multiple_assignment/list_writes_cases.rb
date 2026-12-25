# A list that a def or an object holds, written in one of several ways and then changed by a method of another line.
W = {
  "plain" => "%s = [1]", "targets" => "%s, zb = [1], 2", "targets, second" => "zb, %s = 2, [1]", "targets, one" => "%s, = [1], 2", "targets, nested" => "(%s, zb), zc = [[1], 2], 3", "targets from a list" => "%s, zb = [[1], 2]", "targets from a method" => "%s, zb = zpair",
  "a rest" => "zb, *%s = 2, 1", "a rest alone" => "*%s = 1", "or" => "%s ||= [1]", "two names" => "zb = %s = [1]", "a branch" => "%s = zb ? [1] : [2]", "a begin" => "%s = begin; [1]; end", "in a condition" => "if (%s = [1]) then 1 end",
  "in parentheses" => "(%s = [1])", "in a block" => "%s = nil\n    [1].each { %s = [1] }", "targets in a block" => "%s = nil\n    [1].each { %s, zb = [1], 2 }", "a block's parameters" => "%s = nil\n    [[1, 2]].each { |(k)| %s, zb = [k], 2 }", "map" => "%s = [1].map { _1 + 1 }", "a plus" => "%s = [1]\n    %s += [2]",
  "to_a" => "%s = (1..2).to_a", "Array()" => "%s = Array(1)", "a splat" => "%s = [*1..2]", "a dup" => "%s = [1].dup", "then" => "%s = 1.then { [_1] }", "a rescue" => "%s = [1] rescue [2]", "partition" => "%s, zb = [1, 2].partition(&:odd?)", "for" => "for %s in [[1]] do end", "a send" => "%s = [1].public_send(:itself)", "each_with_object" => "%s = [1].each_with_object([]) { |e, l| l << e }"
}.freeze
P = "  def zpair = [[1], 2]\n  def zput(l) = l << \"s\"\n"
CASES = W.flat_map do |name, way|
  own = way.gsub("%s", "@zl")
  mine = way.gsub("%s", "zl")
  [
    ["#{name}: a variable, changed", "class Q\n  def initialize\n    zb = nil\n    #{own}\n  end\n  def zadd(x) = @zl << x\n  def get = @zl\n#{P}end\nclass Go\n  def go = Q.new.tap { _1.zadd(\"s\") }.get\nend\n", "Go.new.go", "Q@zl"],
    ["#{name}: a variable, handed on", "class Q\n  def initialize\n    zb = nil\n    #{own}\n    zput(@zl)\n  end\n  def get = @zl\n#{P}end\n", "Q.new.get", "Q@zl"],
    ["#{name}: a local, handed on", "class Q\n  def get\n    zb = nil\n    #{mine}\n    zput(zl)\n    zl\n  end\n#{P}end\n", "Q.new.get", "Q#get"],
    ["#{name}: a local, changed", "class Q\n  def get\n    zb = nil\n    #{mine}\n    zl << zs\n    zl\n  end\n  def zs = JSON.parse('\"s\"')\n#{P}end\n", "require \"json\"; Q.new.get", "Q#get"]
  ]
end.reject { |name, *| name.match?(/\A(for|plain|x)?: z/) }.freeze
