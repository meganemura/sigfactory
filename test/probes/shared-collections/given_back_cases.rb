# frozen_string_literal: true

# A method that gives back the list it was handed from inside another
# expression. Its caller adds a String to what it gets, which is the same list.
WAYS = [
  "f", "f.size > 0 ? f : f", "f if f.size > 0", "f unless f.empty?", "f || x", "x && f", "x and f", "case f.size\nwhen 1 then f\nend", "case f.size\nin Integer then f\nend", "begin\n  f\nend",
  "begin\n  raise \"a\"\nrescue\n  f\nend", "begin\n  f\nensure\n  1\nend", "1.then { f }", "-> { f }.call", "(-> { f }).()", "proc { f }.()", "lambda { f }[]", "lambda do\n  return f\nend.call", "[1].map { f }.first", "(g = f)", "g = f\ng", "g, _h = f, 1\ng",
  "while true do break f end", "loop { break f }", "f.reject! { true } || f", "{}.fetch(:a) { f }", "f.tap { _1.size }", "f.each { _1 }", "f.itself", "[*[f]].first", "{ k: f }[:k]", "Array(f)", "catch(:a) { throw :a, f }", "g = nil\ng ||= f",
  "return f if x\n[2]", "return x ? f : [2]", "raise \"a\" unless x\nf\nrescue\n  [2]", "x\nrescue\n  1\nelse\n  f", "f => g\ng", "f => [*] => g\ng", "[f].first", "[1, f].last", "[[f]].dig(0, 0)", "f.then { |g| x ? g : g }", "(x; f)", "!x ? nil : (1; f)", "f.freeze.frozen? ? f : f",
  "yield_to { f }", "own(f)", "own { f }", "send(:own, f)", "method(:own).call(f)", "f&.itself", "f.public_send(:itself)", "f.instance_eval { self }", "binding.local_variable_get(:f)", "f.method(:itself).call", "[f].each { |g| return g }", "for g in [f] do return g end", "ObjectSpace.garbage_collect\nf",
  "f.dup", "f.map { _1 }", "[*f]", "f + []"
].freeze
CASES = WAYS.map do |way|
  source = "class Q\n  def go\n    l = [1]\n    a = pick(l)\n    a << \"s\" unless a.frozen?\n    l.last\n  end\n\n  private\n\n  def x = true\n  def yield_to = yield\n  def own(a = nil) = block_given? ? yield : a\n\n  def pick(f)\n    #{way.gsub("\n", "\n    ")}\n  end\nend\n"
  [way.lines.map(&:strip).join("; "), source, "Q.new.go", "Q#go"]
end.freeze
