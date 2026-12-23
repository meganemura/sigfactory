# [name, source, run-time expression, target]: arms of which one is untyped in
# a part, as `[p]` beside `["s"]`, which the checker takes to hold each other.
J = ->(body) { "class Q\n  def get(c = false, p = :kept)\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["BJ1 arrays, the untyped one last", J.("c ? [\"s\"] : [p]"), "Q.new.get", "Q#get"],
  ["BJ2 arrays, the untyped one first", J.("!c ? [p] : [\"s\"]"), "Q.new.get", "Q#get"],
  ["BJ3 hashes, the untyped one first", J.("!c ? { a: p } : { a: \"s\" }"), "Q.new.get", "Q#get"],
  ["BJ4 case of arrays", J.("case c when false then [p] else [\"s\"] end"), "Q.new.get", "Q#get"],
  ["BJ5 rescue", J.("begin; raise ArgumentError; [\"s\"]; rescue ArgumentError; [p]; end"), "Q.new.get", "Q#get"],
  ["BJ6 or of arrays", J.("(c ? [\"s\"] : nil) || [p]"), "Q.new.get", "Q#get"],
  ["BJ7 an exit of each", J.("return [p] unless c\n[\"s\"]"), "Q.new.get", "Q#get"],
  ["BJ8 a local", J.("y = !c ? [p] : [\"s\"]\ny"), "Q.new.get", "Q#get"],
  ["BJ9 a multiple when", J.("[1].map { |x| !c ? [p] : [\"s\"] }.first"), "Q.new.get", "Q#get"],
  ["BJ10 hash of a hash in a map", J.("[1].map { |x| { a: 1, b: p } }.first"), "Q.new.get", "Q#get"],
  ["BJ11 values of a hash in a map", J.("[1].map { |x| { a: 1, b: p } }.map(&:values)"), "Q.new.get", "Q#get"],
  ["BJ12 a hash merged", J.("{ a: 1 }.merge({ b: p })"), "Q.new.get", "Q#get"],
  ["BJ13 a hash in an array", J.("[{ a: 1, b: p }].first"), "Q.new.get", "Q#get"],
  ["BJ14 a tuple", J.("!c ? [1, p] : [1, \"s\"]"), "Q.new.get", "Q#get"]
]
CASES.push(
  ["BJ15 flat_map, the untyped one first", J.("[1].flat_map { |x| !c ? [p] : [\"s\"] }.first"), "Q.new.get", "Q#get"],
  ["BJ16 with a nil arm", J.("[1].map { |x| if c then [\"s\"] elsif c.nil? then nil else [p] end }.first"), "Q.new.get", "Q#get"],
  ["BJ17 two open ones", J.("[1].map { |x| !c ? { a: p } : { p => \"s\" } }.first"), "Q.new.get", "Q#get"],
  ["BJ18 an enumerator", J.("[1].map { |x| !c ? [p] : [\"s\"].each }.first"), "Q.new.get", "Q#get"],
  ["BJ19 typed arms stay", J.("[1].map { |x| c ? [\"s\"] : [\"t\"] }.first"), "Q.new.get", "Q#get"],
  ["BJ20 array and text", J.("[1].map { |x| c ? \"s\" : [p] }.first"), "Q.new.get", "Q#get"],
  ["BJ21 kwsplat", J.("h = { b: p }\n[1].map { |x| { a: 1, **h } }.first.values"), "Q.new.get", "Q#get"],
  ["BJ22 while value", J.("[1].map { |x| if c then 1 end || p }.first"), "Q.new.get", "Q#get"],
  ["BJ23 case in", J.("[1].map { |x| case x\nin 2 then \"s\"\nin Integer then p\nend }.first"), "Q.new.get", "Q#get"],
  ["BJ24 ensure", J.("[1].map { |x| begin; c ? \"s\" : p; ensure; 1; end }.first"), "Q.new.get", "Q#get"],
  ["BJ25 rescue else", J.("[1].map { |x| begin; 1; rescue; 2; else; p; end }.first"), "Q.new.get", "Q#get"],
  ["BJ26 safe navigation", J.("[1].map { |x| c ? \"s\" : p&.itself }.first"), "Q.new.get", "Q#get"],
  ["BJ27 op-asgn", J.("[1].map { |x| y = c ? \"s\" : nil; y ||= p; y }.first"), "Q.new.get", "Q#get"],
  ["BJ28 masgn", J.("a, b = c ? [\"s\", 1] : [p, p]\n[1].map { a }.first"), "Q.new.get", "Q#get"],
  ["BJ29 range", J.("[1].map { |x| ((c ? 1 : p)..2) }.first"), "Q.new.get(false, 0)", "Q#get"],
  ["BJ30 string to proc", J.("%w[a].map(&(c ? :upcase : p)).first"), "Q.new.get(false, :to_sym)", "Q#get"]
)
