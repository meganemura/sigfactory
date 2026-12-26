# frozen_string_literal: true

# A list or a hash that only a block names, and that the block changes, or
# gives another default, before the method reads it.
r = ->(b) { "class R\n  def run\n#{b.gsub(/^/, "    ")}\n  end\nend\n" }
c = ->(n, b) { [n, r.(b), "R.new.run", "R#run"] }
CASES = [
  c.("CD1 control: a literal read in place", "{ a: 1 }[:a]"),
  c.("CD2 control: a tap that only reads", "[1].tap { |l| l.size }.last"),
  c.("CD3 a default set in a block", "{ a: 1 }.tap { |h| h.default = \"s\" }[:c]"),
  c.("CD4 a default block set in a block", "{ a: 1 }.tap { |h| h.default_proc = ->(_, _) { \"s\" } }[:c]"),
  c.("CD5 a default set by send", "{ a: 1 }.tap { |h| h.send(:default=, \"s\") }[:c]"),
  c.("CD6 a store by send", "[1].tap { |l| l.send(:push, \"s\") }.last"),
  c.("CD7 a default set in then", "{ a: 1 }.then { |h| h.default = \"s\"; h }[:c]"),
  c.("CD8 a default set by a numbered parameter", "{ a: 1 }.tap { _1.default = \"s\" }[:c]"),
  c.("CD9 a default set by it", "{ a: 1 }.tap { it.default = \"s\" }[:c]"),
  c.("CD10 a local of a tap", "h = { a: 1 }.tap { |x| x.default = \"s\" }\nh[:c]"),
  c.("CD11 a store on self in instance_eval", "{ a: 1 }.instance_eval { store(:c, \"s\"); self }[:c]"),
  c.("CD12 a push on self in instance_eval", "[1].instance_eval { push(\"s\"); self }.last"),
  c.("CD13 a push on self in instance_exec", "[1].instance_exec(1) { self << \"s\"; self }.last"),
  c.("CD14 a default read by values_at", "{ a: 1 }.tap { |h| h.default = \"s\" }.values_at(:c).first"),
  c.("CD15 a symbol for a block", "[1].tap(&:clear).push(2).last"),
  c.("CD16 a method object for a block", "[1].tap(&method(:fill)).last").then { |n, t, x, m| [n, t.sub("class R\n", "class R\n  def fill(l) = l.push(\"s\")\n"), x, m] },
  c.("CD17 one put in a call before the tap", "[1, 2].map { |x| x + 1 }.tap { |l| l.send(:push, \"s\") }.last"),
  c.("CD18 control: a tap of a read by name", "[1].tap(&:size).last"),
].freeze
