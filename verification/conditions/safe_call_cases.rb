# frozen_string_literal: true

# A safe call before an `and`, and conditions inside conditions: what the value is where a part is nil. `f` is the call
# with false, `t` the call with true.
src = "class Src\n  def self.word = 'w'.dup\n  def self.maybe(flag) = flag ? 'm'.dup : nil\n  def self.num(flag) = flag ? 'm'.size : nil\nend\n"
one = ->(body) { "#{src}class Q\n  def initialize = @kept = nil\n  def keep(flag) = @kept = Src.maybe(flag)\n  def got(flag)\n    #{body.gsub("\n", "\n    ")}\n  end\nend\nclass Go\n  def go = Q.new.got(true)\nend\n" }
v = ->(name, body) { [[name + " f", one.(body), "Q.new.got(false)", "Q#got"]] }
w = ->(name, body) { [[name + " t", one.(body), "Q.new.got(true)", "Q#got"]] }
CASES = [
 v.("1 maybe&.size && word", "Src.maybe(flag)&.size && Src.word"),
 v.("2 local", "x = Src.maybe(flag)\nx&.size && Src.word"),
 v.("3 local kept", "x = Src.maybe(flag)&.size\nx && Src.word"),
 v.("4 and", "Src.maybe(flag)&.size and Src.word"),
 v.("5 in a local", "y = (Src.maybe(flag)&.size && Src.word)\ny"),
 v.("6 text", "Src.maybe(flag)&.upcase && \"a\""),
 v.("7 three", "Src.maybe(flag)&.upcase && Src.word && 1"),
 v.("8 with an or", "(Src.maybe(flag)&.upcase && 1) || :none"),
 v.("9 ivar", "keep(flag)\n@kept&.size && Src.word"),
 v.("10 if", "if Src.maybe(flag)&.size\n  1\nend"),
 v.("11 chain", "Src.maybe(flag)&.upcase&.size && 1"),
 v.("12 predicate", "Src.maybe(flag)&.empty? && 1"),
 v.("13 or", "Src.maybe(flag)&.upcase || 1"),
 v.("14 ternary", "Src.maybe(flag)&.size ? 1 : :none"),
 v.("15 unless", "return :none unless Src.maybe(flag)&.size\n1"),
 v.("16 not", "!Src.maybe(flag)&.size"),
 v.("17 parens", "(Src.maybe(flag)&.size) && 1"),
 v.("18 right side", "Src.num(true) && Src.maybe(flag)&.size && 1"),
 v.("19 case", "case\nwhen Src.maybe(flag)&.size then 1\nend"),
 w.("20 nested", "Src.num(flag) && (Src.word || 1) || nil"),
 w.("21 nested alone", "Src.num(flag) && (Src.word || 1)"),
 w.("22 nested maybe", "Src.num(flag) && (Src.maybe(!flag) || 1)"),
 w.("23 nested in or", "Src.maybe(!flag) || (Src.maybe(flag) && 1)"),
 w.("24 nested or local", "y = Src.num(flag) && (Src.maybe(flag) || :k)\ny"),
 w.("25 nested, or word", "(Src.num(flag) && (Src.maybe(flag) || :k)) || 1"),
 w.("26 nested, or word, no parens", "Src.num(flag) && (Src.maybe(flag) || :k) || 1"),
].flatten(1)
