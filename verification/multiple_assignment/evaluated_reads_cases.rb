# frozen_string_literal: true

# A list read by a text or a block that runs on its object, then given a
# string by the caller. `@rows` holds [1]. In the form of bin/probe.
READS = {
  "instance_eval of a text" => "instance_eval(\"@rows\")",
  "instance_eval of a text, on self" => "self.instance_eval(\"@rows\")",
  "instance_eval of a heredoc" => "instance_eval(<<~RUBY)",
  "instance_eval of a block" => "instance_eval { @rows }",
  "instance_exec" => "instance_exec { @rows }",
  "instance_exec of a value" => "instance_exec(1) { |_| @rows }",
  "instance_eval of a reader" => "instance_eval(\"rows\")",
  "instance_eval of a symbol's block" => "instance_eval(&:rows)",
  "class_eval" => "Q.zrows(self)",
  "eval" => "eval(\"@rows\")",
  "Kernel.eval" => "Kernel.eval(\"@rows\", binding)",
  "binding.eval" => "binding.eval(\"@rows\")",
  "binding.receiver" => "binding.receiver.instance_eval(\"@rows\")",
  "binding.receiver, a reader" => "binding.receiver.rows",
  "a text in a local" => "text = \"@rows\"\ninstance_eval(text)",
  "a text in a constant" => "instance_eval(TEXT)",
  "a text, tap" => "tap { |one| @got = one.instance_eval(\"@rows\") }\n@got",
  "from another class" => "Reader.new.read(self)",
  "from another class, a block" => "Reader.new.run(self)",
  "from another class, a text" => "Reader.new.eval(self)"
}.freeze
USES = { "<<" => "rows << \"a\"", "in the text" => nil }.freeze
READER = "class Reader\n  def read(one) = one.rows\n  def run(one) = one.instance_eval { @rows }\n  def eval(one) = one.instance_eval(\"@rows\")\nend\n"
CASES = READS.flat_map do |name, read|
  lines = read.lines.map(&:chomp)
  last = lines.pop
  text = [*lines, "rows = #{last}", *("  @rows\nRUBY" if last.include?("<<~")), "rows << \"a\""].join("\n")
  at_once = [*lines, "#{last.include?("<<~") ? last.sub("<<~RUBY)", "<<~RUBY) << \"a\"\n  @rows\nRUBY") : "(#{last}) << \"a\""}"].join("\n")
  reader = "  def rows = @rows\n" if text.match?(/\brows"\)|&:rows|\.rows$|\.read\(/) && !text.include?("instance_eval(\"@rows\")")
  [["", text], [", at once", at_once]].map do |more, body|
    ["#{name}#{more}", "class Q\n  TEXT = \"@rows\"\n  def initialize = @rows = [1]\n  def go\n#{body.gsub(/^/, "    ")}\n  end\n  def last = @rows.last\n#{reader}#{"  def self.zrows(one) = one.instance_eval(\"@rows\")\n" if body.include?("zrows")}end\n#{READER if body.include?("Reader")}",
      "q = Q.new; q.go; q.last", "Q#last"]
  end
end + [
  ["a text that adds", "class Q\n  def initialize = @rows = [1]\n  def go = instance_eval(\"@rows << 'a'\")\n  def last = @rows.last\nend\n", "q = Q.new; q.go; q.last", "Q#last"],
  ["a text that writes", "class Q\n  def initialize = @rows = [1]\n  def go = instance_eval(\"@rows = ['a']\")\n  def last = @rows.last\nend\n", "q = Q.new; q.go; q.last", "Q#last"],
  ["a text of a hash", "class Q\n  def initialize = @rows = { a: 1 }\n  def go = instance_eval(\"@rows\")[:a] = \"a\"\n  def last = @rows[:a]\nend\n", "q = Q.new; q.go; q.last", "Q#last"],
  ["a text gives it out", "class Q\n  def initialize = @rows = [1]\n  def go = instance_eval(\"@rows\")\n  def last = @rows.last\nend\nclass User\n  def use(one) = one.go << \"a\"\nend\n", "q = Q.new; User.new.use(q); q.last", "Q#last"],
  ["right, a text that reads a number", "class Q\n  def initialize = @rows = [1]\n  def go = instance_eval(\"1 + 1\")\n  def last = @rows.last\nend\n", "q = Q.new; q.go; q.last", "Q#last"]
]
