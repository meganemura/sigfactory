# frozen_string_literal: true
# A method whose override has a type, and which may be void only where no text reads its value.
W = ->(low, go, top: "", more: "") { "class Top\n  def initialize(a) = @a = a\n  def run_it = @a.fetch(0)\n#{top}end\nclass Low < Top\n#{low}\nend\n#{more}class Caller\n  def go(x = Top.new([:odd]))\n    #{go}\n    nil\n  end\nend\n" }
INT = "  def run_it = 1"
C = {
  "control dropped" => [INT, "x.run_it"],
  "control read" => [INT, "x.run_it.to_s"],
  "low reads super" => ["  def run_it = super.to_s.size", "x.run_it"],
  "low keeps super" => ["  def run_it\n    v = super\n    v ? 1 : 2\n  end", "x.run_it"],
  "low lists super" => ["  def run_it = [super].size", "x.run_it"],
  "low zsuper in a block" => ["  def run_it = [1].map { |_| super() }.size", "x.run_it"],
  "read on low alone" => [INT, "Low.new([1]).run_it + 1; x.run_it"],
  "read on a union" => [INT, "y = [Top.new([:odd]), Low.new([1])].first; puts(y.run_it)"],
  "read on unknown" => [INT, "x.run_it; other(x)", { more: "class Oth\n  def other(z) = puts(z.run_it)\nend\n" }],
  "read below with no def" => [INT, "x.run_it; Mid.new([:odd]).run_it.to_s", { more: "class Mid < Top\nend\n" }],
  "alias in low" => ["  alias old_run run_it\n  def run_it = 1\n  def both = old_run.to_s", "x.run_it"],
  "alias in top" => [INT, "x.run_it; puts(x.old_run)", { top: "  alias old_run run_it\n" }],
  "symbol to proc" => [INT, "x.run_it; puts([x].map(&:run_it))"],
  "method object" => [INT, "x.run_it; puts(x.method(:run_it).call)"],
  "public send" => [INT, "x.run_it; puts(x.public_send(:run_it))"],
  "top calls itself" => [INT, "x.run_it", { top: "  def twice = [run_it, 1]\n" }],
  "third below reads super" => [INT, "x.run_it", { more: "class Bot < Low\n  def run_it = super + 1\nend\nclass Side < Top\n  def run_it = super.to_s\nend\n" }],
  "untyped below typed" => ["  def initialize(a) = @a = a\n  def run_it = @a.fetch(1)", "Low.new([1, 2]).run_it.to_s; x.run_it", { more: "class Bot < Top\n  def run_it = 1\nend\n" }],
  "module above" => ["  include Mix\n  def run_it = 1 + super.to_i", "x.run_it", { more: "" }]
}
CASES = C.map { |n, (low, go, o)| [n, (n == "module above" ? "module Mix\n  def run_it = @a.fetch(0)\nend\n" : "") + W.(low, go, **(o || {})), ":odd", n == "module above" ? "Mix#run_it" : "Top#run_it"] }.freeze
