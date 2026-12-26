# frozen_string_literal: true

# A text that is run on self reads the variables it spells, so what it gives
# out may change the collection one of them holds.
GETS = {
  "instance_eval" => "instance_eval(\"@kept\") << \"x\"",
  "on self" => "self.instance_eval(\"@kept\") << \"x\"",
  "changed in it" => "instance_eval(\"@kept << 'x'\")",
  "a heredoc" => "instance_eval(<<~CODE)\n      @kept.push('x')\n    CODE",
  "a name kept apart" => "code = \"@kept\"\n    instance_eval(code) << \"x\"",
  "a name filled in" => "part = \"kept\"\n    instance_eval(\"@\#{part}\") << \"x\"",
  "a name cut in two" => "part = \"pt\"\n    instance_eval(\"@ke\#{part}\") << \"x\"",
  "a text put together" => "instance_eval(\"@\" + \"kept\") << \"x\"",
  "sent" => "send(:instance_eval, \"@kept\") << \"x\"",
  "sent by a string" => "public_send(\"instance_eval\", \"@kept\") << \"x\"",
  "a method object" => "method(:instance_eval).call(\"@kept\") << \"x\"",
  "eval" => "eval(\"@kept\") << \"x\"",
  "a binding" => "binding.eval(\"@kept\") << \"x\"",
  "a def in a class_eval" => "self.class.class_eval(\"def kept_row = @kept\")\n    kept_row << \"x\"",
  "a def with its name filled in" => "part = \"kept\"\n    self.class.class_eval(\"def \#{part}_row = @\#{part}\")\n    kept_row << \"x\"",
  "a def with one part of it filled in" => "part = \"row\"\n    self.class.class_eval(\"def kept_\#{part} = @kept\")\n    kept_row << \"x\"",
  "given out by a def" => "given_out << \"x\""
}.freeze
CASES = GETS.map do |name, change|
  given = name == "given out by a def" ? "  def given_out = instance_eval(\"@kept\")\n" : ""
  [name, "class Q\n  def initialize = @kept = [1]\n  def go\n    #{change}\n  end\n  def last = @kept.last\n#{given}end\n", "q = Q.new; q.go; q.last", "Q#last"]
end.push(
  ["right: the text reads another variable", "class R\n  def initialize = @kept = [1]\n  def go = instance_eval(\"@other\")\n  def last = @kept.last\nend\n", "R.new.last", "R#last"]
).freeze
