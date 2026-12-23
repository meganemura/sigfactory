# frozen_string_literal: true
# A value that the checker narrows by a local whose type it has wrong, in
# a statement that is no `if` (`x === kind or raise`), and gives again
# under the same name later. The reader's type is in the author's own
# signature, since the checker narrows no reader that sigfactory writes.
g = ->(body, rows, init, extra = "") { { "probe.rb" => "class Q\n  attr_reader :kind, :box\n  def initialize = (#{init})\n#{extra}  def get(on = true)\n#{body.gsub(/^/, "    ")}\n  end\nend\n", "sig/own.rbs" => "class Q\n#{rows}end\n" } }
ks = "  attr_reader kind: ::Integer | ::String | nil\n  attr_reader box: ::Array[::Integer | ::String]\n"
i = "@kind = \"s\"; @box = [\"s\"]"
c = "x = Integer\n[1].each { x = String }\n"
l = "x = 1\n[1].each { x = \"s\" }\n"
nn = "x = nil\n[1].each { x = \"s\" }\n"
CASES = [
  ["control: x one class", g.("x = Integer\nx === kind or raise \"no\"\nkind", ks, "@kind = 1"), "Q.new.get"],
  ["control: literal class", g.("Integer === kind or raise \"no\"\nkind", ks, "@kind = 1"), "Q.new.get"],
  ["or raise", g.("#{c}x === kind or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["|| raise", g.("#{c}(x === kind) || raise(\"no\")\nkind", ks, i), "Q.new.get"],
  ["and raise", g.("#{c}!(x === kind) and raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["and value", g.("#{c}z = nil\n(x === kind) && (z = kind)\nz", ks, i), "Q.new.get"],
  ["case when raise", g.("#{c}case kind\nwhen x then nil\nelse raise \"no\"\nend\nkind", ks, i), "Q.new.get"],
  ["is_a x or raise", g.("#{c}kind.is_a?(x) or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["literal == or raise", g.("#{l}x == kind or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["kind == x or raise", g.("#{l}kind == x or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["nil class", g.("x = NilClass\n[1].each { x = String }\nx === kind or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["fail or", g.("#{c}x === kind or fail\nkind", ks, i), "Q.new.get"],
  ["throw", g.("#{c}x === kind or throw :no\nkind", ks, i), "Q.new.get"],
  ["own bot", g.("#{c}x === kind or stop!\nkind", ks + "  def stop!: () -> bot\n", i, "  def stop! = raise(\"no\")\n"), "Q.new.get"],
  ["local test then raise", g.("#{c}t = x === kind\nt or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["local test then raise unless", g.("#{c}t = x === kind\nraise \"no\" unless t\nkind", ks, i), "Q.new.get"],
  ["raise unless", g.("#{c}raise \"no\" unless x === kind\nkind", ks, i), "Q.new.get"],
  ["raise unless, spaced", g.("#{c}raise \"no\" unless x === kind()\nkind", ks, i), "Q.new.get"],
  ["raise unless self.kind", g.("#{c}raise \"no\" unless x === self.kind\nself . kind", ks, i), "Q.new.get"],
  ["raise unless box.first", g.("#{c}raise \"no\" unless x === box.first\nbox.first()", ks, i), "Q.new.get"],
  ["reader copied by local", g.("#{c}k = kind\nx === k or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["reader copied before", g.("#{c}k = kind\nx === (k = kind) or raise \"no\"\nkind", ks, i), "Q.new.get"],
  ["param", g.("#{c}x === on or raise \"no\"\non", ks, i), "Q.new.get(\"s\")"],
  ["ivar or raise", g.("#{c}x === @kind or raise \"no\"\n@kind", ks, i), "Q.new.get"],
  ["block dead return", g.("#{nn}x or raise\nz = [2].map { |v| v.to_s }\nz.first", ks, i), "Q.new.get"],
  ["ivar set to it", g.("#{nn}@held = x\n@held", ks, i), "Q.new.get"],
  ["box pushed", g.("#{l}@list = []\n@list << x\n@list.first", ks, i), "Q.new.get"],
  ["global", g.("#{l}$held_g = x\n$held_g", ks, i), "Q.new.get"],
  ["local from the narrowed reader", g.("#{c}x === kind or raise \"no\"\ny = kind\ny", ks, i), "Q.new.get"],
  ["reader in an or-write", g.("#{c}x === kind or raise \"no\"\nself.kind ||= 1", ks + "  attr_writer kind: ::Integer | ::String | nil\n", i, "  attr_writer :kind\n"), "Q.new.get"],
  ["nested raise", g.("#{c}if on\n  x === kind or raise \"no\"\nend\nkind", ks, i), "Q.new.get"],
  ["pattern", g.("#{c}kind => ^x\nkind", ks, i), "Q.new.get"],
].freeze
