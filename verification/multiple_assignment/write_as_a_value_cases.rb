# frozen_string_literal: true

# `(a, b = v, 2)` gives the list [v, 2]. Each way hands that value on; the
# element that v gives may be nil, or of another class than the type says.
# In the form of bin/probe. The targets are never `keep`: it is written `[Value] (Value) -> Value`, which
# holds a nil too, but bin/probe calls it wrong for one.
VALUES = { "a nil" => ["Integer(\"bad\", exception: false)", "nil"], "a value" => ["run(false)", "nil"], "a number" => ["1", "1"], "an open overload" => ["Integer(\"bad\", exception: f)", "nil"] }.freeze
WAYS = {
  "a local" => "pair = (a, b = V, 2)\npair",
  "a target" => "pair, _ = (a, b = V, 2), nil\npair",
  "a target in parentheses" => "pair, _ = ((a, b = V, 2)), nil\npair",
  "a target beside a rest" => "pair, *_ = [(a, b = V, 2)]\npair",
  "parentheses" => "((a, b = V, 2))",
  "a condition" => "true ? (a, b = V, 2) : [3]",
  "a list" => "[(a, b = V, 2)].first",
  "a hash" => "{ k: (a, b = V, 2) }[:k]",
  "an argument" => "itself.then { (a, b = V, 2) }",
  "a variable" => "@v = (a, b = V, 2)\n@v",
  "an or" => "pair = nil\npair ||= (a, b = V, 2)\npair",
  "a begin" => "begin\n  a, b = V, 2\nend"
}.freeze
CASES = VALUES.flat_map do |word, (value, _)|
  WAYS.flat_map do |name, body|
    lines = body.gsub("V", value).lines(chomp: true)
    text = lines.join("\n").gsub(/^/, "    ")
    # In one def, the last expression of the way is the pair.
    here = (name == "a begin" ? "pair = #{lines.join("\n")}" : [*lines[..-2], "pair = #{lines.last}"].join("\n")).gsub(/^/, "    ")
    keep = "  private def keep(value) = value\nend\n"
    head = "class Q\n  def run(other = true) = other ? 1 : nil\n"
    apart = "#{head}  def zpair(f = false)\n#{text}\n  end\n"
    [["#{word}, #{name}, handed on", "#{apart}  def go = keep(zpair.first)\n#{keep}", "Q#go"],
      ["#{word}, #{name}, first", "#{apart}  def go = zpair[0]\n#{keep}", "Q#go"],
      ["#{word}, #{name}, handed on in the def", "#{head}  def go(f = false)\n#{here}\n    keep(pair.first)\n  end\n#{keep}", "Q#go"],
      ["#{word}, #{name}, an index in the def", "#{head}  def go(f = false)\n#{here}\n    pair[0]\n  end\n#{keep}", "Q#go"]].map { |label, source, target| [label, source, "Q.new.go", target] }
  end
end.freeze
