# frozen_string_literal: true

# A local whose first write is `||=`, `&&=`, or stands in a condition, with
# a list that another method of the class changes. In the form of bin/probe.
whole = ->(body, more = "") { "class Q\n  def get(given = nil)\n#{body.gsub(/^/, "    ")}\n  end\n  def zput(l) = l << \"s\"\n#{more}end\nQ.new.get\n" }
WRITES = {
  "=" => "zl = [1]",
  "||=" => "zl ||= [1]",
  "nil, then ||=" => "zl = nil\nzl ||= [1]",
  "a parameter, ||=" => "zl = given\nzl ||= [1]",
  "= and &&=" => "zl = true\nzl &&= [1]",
  "in an if" => "if (zl = [1]) then 1 end",
  "in an or" => "given || (zl = [1])",
  "in an unless" => "unless given then zl = [1] end",
  "by an if's value" => "zl = if given then [2] else [1] end",
  "in a while" => "while zl.nil? do zl = [1] end",
  "after a return" => "return [0] if given\nzl = [1]",
  "in a begin" => "begin\n  zl = [1]\nend",
  "||= in a block" => "zl = nil\n1.times { zl ||= [1] }",
  "a second name, ||=" => "zk = [1]\nzl ||= zk",
  "||= of a method's list" => "zl ||= Array.new(1) { 1 }"
}.freeze
CHANGES = {
  "a method" => "zput(zl)",
  "a method through a name" => "zm = zl\nzput(zm)",
  "a method of self" => "self.zput(zl)",
  "a block" => "[zl].each { |l| zput(l) }",
  "itself" => "zl << \"s\""
}.freeze
CASES = WRITES.flat_map { |name, write| CHANGES.map { |by, change| ["#{name}, #{by}", whole.("zb = nil\n#{write}\n#{change}\nzl"), "Q.new.get", "Q#get"] } } +
  [["right, ||= and no change", whole.("zl ||= [1]\nzl"), "Q.new.get", "Q#get"], ["right, = and no change", whole.("zl = [1]\nzl"), "Q.new.get", "Q#get"]]

# What such a list gives to a place beyond the def's own end.
ON = {
  "its last" => ["zl.last", "Q.new.get", "Q#get"],
  "a name for its last" => ["zn = zl.last\nzn", "Q.new.get", "Q#get"],
  "a variable" => ["@held = zl", "q = Q.new; q.get; q.held", "Q#held"],
  "a variable for its last" => ["@held = zl.last", "q = Q.new; q.get; q.held", "Q#held"],
  "an argument" => ["ztake(zl.last)", "Q.new.get", "Q#get"],
  "a return" => ["return zl if zl\nnil", "Q.new.get", "Q#get"],
  "a text" => ["zl.map { |one| one }", "Q.new.get", "Q#get"],
  "a sum" => ["zl + [2]", "Q.new.get", "Q#get"],
  "an each" => ["zl.each { |one| @held = one }\nnil", "q = Q.new; q.get; q.held", "Q#held"]
}.freeze
MORE = "  def held = @held\n  private def ztake(one) = one\n"
CASES.concat(WRITES.slice("||=", "nil, then ||=", "a parameter, ||=", "= and &&=", "||= in a block").flat_map do |name, write|
  ON.map { |to, (last, run, target)| ["#{name}, to #{to}", whole.("#{write}\nzput(zl)\n#{last}", MORE), run, target] }
end)
CASES.concat([
  ["right, a String kept", whole.("zs ||= \"a\"\nzs"), "Q.new.get", "Q#get"],
  ["a String, then another by &&=", whole.("zs = \"a\"\nzs &&= 1\nzs"), "Q.new.get", "Q#get"],
  ["a String changed in place", whole.("zs ||= +\"a\"\nzput(zs)\nzs"), "Q.new.get", "Q#get"],
  ["a hash, filled", whole.("zh ||= { a: 1 }\nzfill(zh)\nzh[:a]", "  def zfill(h) = h[:a] = \"s\"\n"), "Q.new.get", "Q#get"],
  ["a hash, merged by &&=", whole.("zh = { a: 1 }\nzh &&= zh.merge(a: \"s\")\nzh[:a]"), "Q.new.get", "Q#get"],
  ["a struct, written", whole.("zb ||= Struct.new(:a).new(1)\nzb.a = \"s\"\nzb.a"), "Q.new.get", "Q#get"],
  ["a box, written", "class Box\n  def initialize(a) = @a = a\n  attr_accessor :a\nend\n#{whole.("zb ||= Box.new(1)\nzb.a = \"s\"\nzb.a")}", "Q.new.get", "Q#get"]
])
