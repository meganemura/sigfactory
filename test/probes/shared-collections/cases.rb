# frozen_string_literal: true

# A constant or a global whose list other code changes under another name,
# read in a def that does not show it. The cases named "stays" change nothing
# the checker did not accept.
q = ->(rest, get = "ARGV.last", more = "") { "#{more}class Q\n  def get = #{get}\n#{rest.gsub(/^(?=.)/, "  ")}\nend\n" }
run = "ARGV.replace(%w[a b]); Q.new.fill rescue nil; Q.new.get"
lib = "class P\n  LIST = [1]\n  def self.all = LIST\nend\n"
sig = "class P\n  LIST: ::Array[::Integer]\n  def self.all: () -> ::Array[::Integer]\nend\n"
two = ->(fill, get = "P::LIST.last", more = "") { { "probe.rb" => "require_relative 'p_list'\n#{more}class Q\n  def get = #{get}\n  def fill\n    #{fill}\n  end\nend\n", "p_list.rb" => lib, "sig/p.rbs" => sig } }
r2 = "Q.new.fill rescue nil; Q.new.get"
CASES = [
  ["a local", q.("def fill\n  x = ARGV\n  x << 1\nend"), run],
  ["another class", q.("def fill = Z.new.fill", "ARGV.last", "class Z\n  def fill\n    x = ARGV\n    x << 1\n  end\nend\n"), run],
  ["itself", q.("def fill = ARGV << 1"), run],
  ["an argument", q.("def fill = add(ARGV)\ndef add(x) = x << 1"), run],
  ["the def's end", q.("def list = ARGV\ndef fill = list << 1"), run],
  ["the end of a def that nothing calls stays", q.("def list = ARGV"), "Q.new.get"], ["the end of a def that a send may name", q.("def list = ARGV\ndef fill(n = :lists.to_s.chop) = send(n) << 1"), run],
  ["other name", q.("def fill\n  x = $*\n  x << 1\nend"), run],
  ["a block", q.("def fill = [1].each { |i| ARGV.tap { |x| x << i } }"), run],
  ["map!", q.("def fill = ARGV.map! { 1 }"), run],
  ["a send", q.("def fill = ARGV.send(:<<, 1)"), run],
  ["a name", q.("def fill = Object.const_get(:ARGV) << 1"), run],
  ["a splat stays", q.("def fill = [*ARGV] << 1"), run],
  ["a text store that ends a def", q.("def fill = ARGV << \"c\""), run],
  ["shift stays", q.("def fill = ARGV.shift"), run],
  ["a read stays", q.("def fill = ARGV.map { 1 }"), run],
  ["at the top", q.("def fill = 1", "ARGV.last", "x = ARGV\nx << 1\n"), "Q.new.get"],
  ["global", q.("def fill\n  x = $LOADED_FEATURES\n  x << 1\nend", "$LOADED_FEATURES.last"), "Q.new.fill; r = Q.new.get; $LOADED_FEATURES.pop; r"],
  ["a constant", two.("x = P::LIST\nx << \"a\""), r2],
  ["a constant, an ivar", two.("@x = P::LIST\n@x << \"a\""), r2],
  ["a constant, or", two.("x = nil || P::LIST\nx << \"a\""), r2],
  ["a constant that a def returns", two.("P::LIST.size"), r2],
  ["a constant beside its class", two.("puts P"), r2]
].map { |name, source, x| [name, source, x, "Q#get"] }.freeze
