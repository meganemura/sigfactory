# frozen_string_literal: true

# The checker takes an attribute of a signature, and `[]` of a Hash or an
# Array, to give the same value twice, so a test of the first read takes nil
# away from the second. Each case changes the object between the two by a
# way that the checker does not follow, and answers nil; the controls change
# nothing.
# [name, source, run-time value, target]
CASES = [
  ["alias", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "other = uri", "other.host = nil", "uri.host"], "nil"],
  ["helper", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "clear(uri)", "uri.host"], "nil"],
  ["constant", ["ADDRESS.host = \"a\"", "return \"x\" unless ADDRESS.host", "other = ADDRESS", "other.host = nil", "ADDRESS.host"], "nil"],
  ["key", ["held = { a: \"b\" }", "return \"x\" unless held[:a]", "other = held", "other.delete(:a)", "held[:a]"], "nil"],
  ["quoted", ["held = { \"a\" => \"b\" }", "return \"x\" unless held[\"a\"]", "other = held", "other.clear", "held['a']"], "nil"],
  ["place", ["held = [\"b\"]", "return \"x\" unless held[0]", "other = held", "other.clear", "held[0]"], "nil"],
  ["filled", ["held = {} #: Hash[Symbol, String]", "held[:a] ||= \"b\"", "other = held", "other.clear", "held[:a]"], "nil"],
  ["loop", ["held = { a: \"b\" }", "other = held", "last = \"x\" #: String?", "return \"x\" unless held[:a]", "2.times do", "  last = held[:a]", "  other.clear", "end", "last"], "nil"],
  ["later", ["held = { a: \"b\" }", "other = held", "return \"x\" unless held[:a]", "read = lambda { held[:a] }", "other.clear", "read.call"], "nil"],
  ["case", ["uri = URI.parse(\"http://a.b\")", "case uri.host", "when nil then return \"x\"", "end", "clear(uri)", "uri.host"], "nil"],
  ["and", ["uri = URI.parse(\"http://a.b\")", "uri.host && clear(uri).nil? && uri.host"], "nil"],
  ["interpolated", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "\"\#{clear(uri)}\"", "uri.host"], "nil"],
  ["enclosing", ["uri = URI.parse(\"http://a.b\")", "clear(uri, uri.host || (return \"x\"))", "uri.host"], "nil"],
  ["modifier", ["uri = URI.parse(\"http://a.b\")", "clear(uri, (return \"x\" unless uri.host))", "uri.host"], "nil"],
  ["block", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "with(uri) { uri.host }"], "nil"],
  ["raised", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "if uri.port", "  clear(uri)", "  raise", "end", "uri.host"], "nil"],  ["kept", ["uri = URI.parse(\"http://a.b\")", "return \"x\" unless uri.host", "uri.host"], "\"a.b\""],
  ["held", ["held = { a: \"b\" }", "return \"x\" unless held[:a]", "size = held[:a].to_s.size + 1", "held[:a]"], "\"b\""]
].map do |name, body, value|
  owner = name.capitalize
  [name, "require \"uri\"\nclass #{owner}\n  ADDRESS = URI.parse(\"http://a.b\")\n  def go\n    #{body.join("\n    ")}\n  end\n  def clear(uri, *) = uri.host = nil\n  def with(uri)\n    clear(uri)\n    yield\n  end\n  #{"alias raise itself" if name == "raised"}\nend\n", value, "#{owner}#go"]
end.map { |name, source, value, target| [name, source, "#{target.split("#").first}.new.go", target] }.freeze
