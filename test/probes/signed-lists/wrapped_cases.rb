# frozen_string_literal: true

# A list that a hand-written signature types, changed under one name and read
# by the method that gives it. The change goes through a list that holds the object. A CONTROL changes nothing, and its type stands.
q = ->(body, more = "") { "class Q\n  def go(f = false)\n#{body.split("; ").map { "    #{_1}\n" }.join}  end\n#{more}end\n" }
src = "class Src\n  def initialize = @l = [1]\n  def items = @l\nend\n"
sig = "class Src\n  def items: () -> ::Array[::Integer]\nend\n"
c = ->(body) { { "probe.rb" => "require_relative 'src'\n" + q.(body), "src.rb" => src, "sig/src.rbs" => sig } }
own = "  def initialize = @l = [1]\n  def items = @l\n"
CASES = [
  ["declared, [S].first", c.("o = Src.new; a = [o.items].first; a << 'x'; o.items.last")],
  ["declared, [S][0]", c.("o = Src.new; a = [o.items]; a[0] << 'x'; o.items.last")],
  ["declared, [*[S]]", c.("o = Src.new; a = [*[o.items]]; a.last << 'x'; o.items.last")],
  ["declared, hash", c.("o = Src.new; a = { k: o.items }; a[:k] << 'x'; o.items.last")],
  ["declared, hash first", c.("o = Src.new; a = { k: o.items }.values.first; a << 'x'; o.items.last")],
  ["declared, dig", c.("o = Src.new; a = [[o.items]].dig(0, 0); a << 'x'; o.items.last")],
  ["declared, to_a", c.("o = Src.new; a = [o.items].to_a.first; a << 'x'; o.items.last")],
  ["declared, max_by", c.("o = Src.new; a = [o.items].max_by(&:size); a << 'x'; o.items.last")],
  ["declared, plain", c.("o = Src.new; a = o.items; a << 'x'; o.items.last")],
  ["inferred ivar, [S].first", q.("a = [@l].first; a << 'x'; @l.last", "  def initialize = @l = [1]\n")],
  ["inferred ivar, [S][0]", q.("a = [@l]; a[0] << 'x'; @l.last", "  def initialize = @l = [1]\n")],
  ["inferred self method", q.("a = [items].first; a << 'x'; items.last", own)],
  ["local, [x].first", q.("x = [1]; a = [x].first; a << 'x'; x.last")],
  ["local, [x][0]", q.("x = [1]; a = [x]; a[0] << 'x'; x.last")],
  ["inferred other object", "class Src\n  def initialize = @l = [1]\n  def items = @l\nend\n" + q.("o = Src.new; a = [o.items].first; a << 'x'; o.items.last")],
  ["inferred new list each time", "class Src\n  def items = [1]\nend\n" + q.("o = Src.new; i = o.items; a = [i].first; a << 'x'; i.last")],
  ["library, File::ALT, ARGV", q.("ARGV.replace(['a']); a = [ARGV].first; a << 1; ARGV.last")],
  ["library, $LOAD_PATH", q.("a = [$LOAD_PATH].first; a << 1; v = $LOAD_PATH.last; $LOAD_PATH.pop; v")],
  ["library, ENV-like Struct", q.("s = 'a b'.split; a = [s].first; a << 1; s.last")],
  ["library, Method#parameters-like", q.("m = 'ab'.match(/(a)/); a = [m.to_a].first; a << 1; m.to_a.last")],
].map { |n, s| [n, s, "Q.new.go", "Q#go"] }.freeze
