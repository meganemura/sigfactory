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
