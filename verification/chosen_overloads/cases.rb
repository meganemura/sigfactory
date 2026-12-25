# frozen_string_literal: true

# A call whose overload an untyped value chose, beside a literal of the class
# that the checker takes for it, in ways to join the two beside those of
# test/probes/branch-ends/chosen_cases.rb. `C` is the call. It gives a String,
# and the first overload says Integer. In the form of bin/probe.
SIG = "class P\n  def load: (::Integer) -> ::Integer | (untyped) -> ::String\nend\n"
LIB = "class P\n  def load(n) = n.is_a?(Integer) ? 1 : \"a\"\nend\n"
WAYS = {
  "unless" => "unless x.nil? then C else 1 end",
  "a modifier" => "return C if x\n1",
  "a return in the middle" => "return 1 if x.nil?\nC",
  "and" => "x && C",
  "or" => "nil || C",
  "a local in both" => "y = 1\ny = C if x\ny",
  "a local in a branch" => "y = x.nil? ? 1 : C\ny",
  "a pattern" => "case x\nin nil then 1\nin _ then C\nend",
  "a pattern with a guard" => "case x\nin nil then 1\nin y if y then P.new.load(y)\nend",
  "a rescue" => "begin\n  Integer(\"z\")\nrescue ArgumentError\n  C\nend",
  "a rescue modifier" => "Integer(\"z\") rescue C",
  "a rescue's else" => "begin\n  1\nrescue ArgumentError\n  2\nelse\n  C\nend",
  "a loop's break" => "loop { break C }",
  "a while's break" => "y = while true do break C end\ny",
  "a block" => "[1].map { x ? C : 1 }.first",
  "a block's next" => "[1].map { next C if x\n1 }.first",
  "a list" => "[1, C].last",
  "a hash" => "{ a: 1, b: C }[:b]",
  "a fetch's block" => "{ a: 1 }.fetch(:b) { C }",
  "a fetch's default" => "{ a: 1 }.fetch(:b, C)",
  "a dig" => "{ a: { b: C } }.dig(:a, :b)",
  "a then" => "x.then { |y| P.new.load(y) }",
  "a tap and a local" => "y = 1\n1.tap { y = C }\ny",
  "a lambda" => "->(y) { P.new.load(y) }.call(x)",
  "a method object" => "P.new.method(:load).call(x)",
  "public_send" => "P.new.public_send(:load, x)",
  "map by a method object" => "[x].map(&P.new.method(:load)).first",
  "a safe call" => "P.new&.load(x)",
  "a private method" => "zload(x)",
  "a private method, a branch" => "x ? zload(x) : 1",
  "a variable" => "@y = x ? C : 1\n@y",
  "a variable by ||=" => "@y ||= C\n@y",
  "a splat" => "P.new.load(*[x])",
  "two targets" => "y, z = C, 1\ny",
  "a target of a branch" => "y, z = (x ? [C, 1] : [1, 1])\ny",
  "the value of a write" => "(y = C)",
  "in parentheses" => "(x.nil? ? 1 : (C))",
  "a nested branch" => "x.nil? ? 1 : (x == 1 ? 2 : C)",
  "an elsif" => "if x.nil? then 1 elsif x == 1 then 2 else C end",
  "an ensure" => "begin\n  C\nensure\n  1\nend",
  "a max" => "[1, C].max_by { _1.to_s }",
  "a sum of lists" => "([1] + [C]).last",
  "a catch" => "catch(:z) { throw :z, C }",
  "a value of JSON" => "P.new.load(JSON.parse(x.to_json))"
}.freeze
CASES = WAYS.map do |name, body|
  text = body.gsub(/\bC\b/, "P.new.load(x)").gsub(/^/, "    ")
  [name, { "probe.rb" => "require \"json\"\nrequire_relative \"p_load\"\nclass Q\n  def get(x)\n#{text}\n  end\n  private def zload(y) = P.new.load(y)\nend\n", "p_load.rb" => LIB, "sig/p.rbs" => SIG }, "Q.new.get(\"x\")"]
end + [["right, literals alone", { "probe.rb" => "require_relative \"p_load\"\nclass Q\n  def get(x)\n    P.new.load(x)\n    x.nil? ? 1 : 2\n  end\nend\n", "p_load.rb" => LIB, "sig/p.rbs" => SIG }, "Q.new.get(\"x\")"]]
