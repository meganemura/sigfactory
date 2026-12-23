# frozen_string_literal: true

# Operators on a value that may be nil: what a run gives beside the type that
# is written. A plain project has no boot to say what nil answers, so these
# need a harness that gives the rule nil's own methods.

HEAD = "class Q\n  def int(on) = on == 1 ? 3 : nil\n  def text(on) = on == 1 ? \"abc\" : nil\n  def list(on) = on == 1 ? [1, 2, 3] : nil\n  def pair(on) = on == 1 ? [1, \"b\"] : nil\n  def map_of(on) = on == 1 ? { a: 1, c: \"x\" } : nil\n  def strs(on) = on == 1 ? { \"a\" => 1 } : nil\n  def words(on) = on == 1 ? [\"a\", nil] : nil\n  def mixed(on) = on == 1 ? 3 : (on == 2 ? \"b\" : (on == 3 ? [4] : nil))\n  def md(on) = \"ab\".match(on == 1 ? /(a)(z)?/ : /q/)\n  def time(on) = on == 1 ? Time.at(5) : nil\n"
c = ->(n, b, x = "Q.new.get") { [n, "#{HEAD}  #{b}\nend\n", x] }
d = ->(n, body, x = "Q.new.get") { c.(n, "def get\n#{body}\n  end", x) }
CASES = [
 c.("match index", "def get = md(1)[2]"), c.("match name", "def get = \"ab\".match(/(?<n>z)?a/)[:n]"), c.("match range", "def get = md(1)[1, 2]"), c.("match last", "def get = md(1)[1..]"),
 c.("list index far", "def get = list(1)[-7]"), c.("list range far", "def get = list(1)[7..]"), c.("list two far", "def get = list(1)[7, 1]"), c.("list step", "def get = list(1)[(0..).step(2)]"),
 c.("list by float", "def get = list(1)[1.7]"), c.("nested index", "def get = [list(1), 1][0][8]"), c.("dig", "def get = [list(1)][0][8]"),
 c.("text two", "def get = text(1)[9, 1]"), c.("text substring", "def get = text(1)[\"z\"]"), c.("text group", "def get = text(1)[/(z)?/, 1]"), c.("text range", "def get = text(1)[9..]"),
 c.("int bit", "def get = int(1)[0]"), c.("int bits", "def get = int(1)[0, 2]"),
 c.("pair far", "def get = pair(1)[5]"), c.("pair range", "def get = pair(1)[0..0]"), c.("pair two", "def get = pair(1)[0, 1]"), c.("pair in hand", "def get(i) = pair(1)[i]", "Q.new.get(1)"), c.("pair by constant", "I = 1\n  def get = pair(1)[I]"),
 c.("hash miss", "def get = strs(1)[\"z\"]"), c.("hash default", "def get = (strs(1) || Hash.new { 3.5 })[\"z\"]"), c.("record miss", "def get = map_of(1)[:zz]"), c.("record text key", "def get = map_of(1)[\"a\"]"), c.("record in hand", "def get(k) = map_of(1)[k]", "Q.new.get(:c)"),
 d.("hash with default", "h = Hash.new(2.5)\nh = nil if rand > 2\nh[:a]"), d.("hash default proc", "h = rand < 2 ? Hash.new { |_, k| k.to_s } : nil\nh[:a]"),
 d.("record or write", "m = map_of(1)\nm[:b] ||= 2.5\nm[:b]"), d.("record write", "m = map_of(1)\nm[:a] = \"t\"\nm[:a]"), d.("hash and write", "m = strs(1)\nm[\"a\"] &&= \"t\"\nm[\"a\"]"), d.("hash plus write", "m = strs(1)\nm[\"a\"] += 1.5\nm[\"a\"]"), d.("hash value of write", "m = strs(1)\nm[\"a\"] += 1.5"),
 d.("list value of write", "l = list(1)\nl[0] = \"z\"\nl[0]"), d.("list plus write", "l = list(1)\nl[0] += 0.5\nl"), d.("list or write far", "l = list(1)\nl[5] ||= \"z\"\nl.last"),
 d.("push then read", "l = list(1)\nl << \"z\"\nl.last"), d.("push chain", "l = list(1)\nl << 1 << \"z\"\nl"), d.("push, value", "l = list(1)\n(l << \"z\")[3]"),
 d.("plus in until", "n = int(1)\nuntil n > 4\nn += 0.5\nend\nn"), d.("plus in begin while", "n = int(1)\nbegin\nn = n * 0.5\nend while n > 1\nn"), d.("plus in each", "n = int(1)\n[0.5].each { |x| n += x }\nn"), d.("plus in loop break", "n = int(1)\nr = loop do\nn += 0.5\nbreak n if n > 4\nend\nr"),
 d.("retry", "n = int(2)\nt = 0\nbegin\nt += 1\nn + 1\nrescue NoMethodError\nn = \"a\"\nt < 2 ? (n = 1.5; retry) : n\nend"),
 c.("both nils", "def get = int(1) + int(1)"), c.("nil on the right", "def get = (1 + int(2) rescue \"r\")"), c.("mixed plus list", "def get = mixed(3) + [\"x\"]"), c.("mixed star text", "def get = mixed(3) * \",\""), c.("mixed index", "def get = mixed(3)[0]"), c.("mixed text index", "def get = mixed(2)[0]"), c.("mixed int index", "def get = mixed(1)[0]"), c.("mixed percent", "def get = mixed(2) % 1"), c.("mixed push", "def get = mixed(2) << \"c\""), c.("mixed push int", "def get = mixed(1) << 2"), c.("mixed push list", "def get = mixed(3) << \"c\""), c.("mixed minus list", "def get = (mixed(3) - [4])"),
 c.("words index", "def get = words(1)[1]"), c.("words plus", "def get = words(1) + [3]"), c.("words nested", "def get = words(1)[0] + \"b\""), c.("words map", "def get = words(1).map { |w| w && w + \"b\" }"),
 c.("sum of a block", "def get = [int(1), 2].sum { |x| x * 0.5 }"), c.("inject block", "def get = [int(1), 2].inject { |a, b| a + b * 0.5 }"), c.("inject start", "def get = [1.5].inject(int(1)) { |a, b| a + b }"), c.("sort by block", "def get = [int(1), 2].sort { |a, b| a - b }"), c.("max of one, nil block", "def get = [int(2)].max { |a, b| a - b }"), c.("each_with_object", "def get = [1].each_with_object(list(1)) { |x, l| l << \"z\" }"),
 c.("method object", "def get = int(1).method(:+).call(1.5)"), c.("compose", "def get = [1.5].map(&int(1).method(:+))"), c.("lambda index", "def f(on) = on == 1 ? ->(x) { x.to_s } : nil\n  def get = f(1)[3]"), c.("lambda shift", "def f(on) = on == 1 ? ->(x) { x.to_s } : nil\n  def get = (f(1) >> ->(s) { s.to_sym }).call(1)"),
 c.("rational of nil", "def get = Rational(int(2), 1, exception: false)"), c.("encode with a fallback", "def get = \"a\".encode(\"UTF-8\", fallback: map_of(2))"), c.("pp to nil", "def get = (require \"pp\"; PP.singleline_pp(\"a\", list(1)))"),
 c.("narrowed", "def get = (x = int(2)) ? x + 1 : x"), c.("narrowed by a rescue", "def get = (int(2) + 1 rescue int(2))"), c.("or", "def get = (int(2) || 1.5) + 1"), c.("chain of comparisons", "def get = int(1) > 1 || int(2) > 1"), c.("case by nil", "def get\n    x = int(2)\n    case x\n    when nil then \"n\"\n    else x + 1\n    end\n  end"),
 c.("yielding index", "def get = Hash.new { |h, k| h[k] = list(1)[k] }.then { |h| h[9] }"), c.("star args index", "def get(*a) = (a.any? ? a : nil)[4]", "Q.new.get(1)"),
 c.("own sig of an operator", "def get = (list(2) <= 1 rescue 3)"),
]
