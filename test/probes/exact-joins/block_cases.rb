# [name, source, run-time expression, target]: a call whose result comes from
# a block that gives an untyped value in one of its arms, or whose own type
# leaves one out.
Q = ->(body) { "class Q\n  def get(c = false, p = 42)\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["GP1 one arm of the block untyped", Q.("1.then { |x| if c then \"s\" else p end }"), "Q.new.get", "Q#get"],
  ["GP2 ternary", Q.("1.then { |x| c ? \"s\" : p }"), "Q.new.get", "Q#get"],
  ["GP3 or", Q.("1.then { |x| (c ? \"s\" : nil) || p }"), "Q.new.get", "Q#get"],
  ["GP4 case", Q.("1.then { |x| case x when 2 then \"s\" else p end }"), "Q.new.get", "Q#get"],
  ["GP5 map", Q.("[1].map { |x| c ? \"s\" : p }"), "Q.new.get", "Q#get"],
  ["GP6 untyped alone", Q.("1.then { |x| p }"), "Q.new.get", "Q#get"],
  ["GP7 fetch default", Q.("{ a: \"s\" }.fetch(:b) { p }"), "Q.new.get", "Q#get"],
  ["GP8 each_with_object", Q.("[1].each_with_object([]) { |x, a| a << p }"), "Q.new.get", "Q#get"],
  ["GP9 inject", Q.("[1].inject(0) { |a, x| p }"), "Q.new.get", "Q#get"],
  ["GP10 inject from text", Q.("[1].inject(\"s\") { |a, x| p }"), "Q.new.get", "Q#get"],
  ["GP11 local in the block", Q.("1.then { |x| y = \"s\"; y = p unless c; y }"), "Q.new.get", "Q#get"],
  ["GP12 and", Q.("1.then { |x| x && p }"), "Q.new.get", "Q#get"],
  ["GP13 begin rescue in the block", Q.("1.then { |x| begin; Integer(\"x\"); rescue ArgumentError; p; end }"), "Q.new.get", "Q#get"],
  ["GP14 rescue modifier", Q.("1.then { |x| Integer(\"x\") rescue p }"), "Q.new.get", "Q#get"],
  ["GP15 do rescue", Q.("1.then do |x|\n  Integer(\"x\")\nrescue ArgumentError\n  p\nend"), "Q.new.get", "Q#get"],
  ["GP16 nested then", Q.("1.then { |x| 2.then { |y| c ? \"s\" : p } }"), "Q.new.get", "Q#get"],
  ["GP17 array of parts", Q.("[1].map { |x| [c ? \"s\" : p] }"), "Q.new.get", "Q#get"],
  ["GP18 to_h", Q.("[1].to_h { |x| [x, c ? \"s\" : p] }"), "Q.new.get", "Q#get"],
  ["GP19 mutable result", Q.("1.then { |x| a = [1]; a << p; a }"), "Q.new.get", "Q#get"],
  ["GP20 the block's own array grows", Q.("[1].map { |x| x }.tap { |a| a << p }"), "Q.new.get", "Q#get"],
  ["GP21 each returns its receiver changed", Q.("a = [1]\na.each { |x| a[0] = p; break_out = 1 }"), "Q.new.get", "Q#get"],
  ["GP22 max_by", Q.("[1, nil].max_by { |x| x.to_i }"), "Q.new.get", "Q#get"],
  ["GP23 find", Q.("[1].find { |x| x == 2 }"), "Q.new.get", "Q#get"],
  ["GP24 sum", Q.("[1].sum { |x| 1.5 }"), "Q.new.get", "Q#get"],
  ["GP25 sum of texts", Q.("[1].sum(\"\") { |x| p }"), "Q.new.get", "Q#get"],
  ["GP26 group_by", Q.("[1].group_by { |x| p }"), "Q.new.get", "Q#get"],
  ["GP27 each_with_index map", Q.("[1].each_with_index.map { |x, i| c ? 1 : p }"), "Q.new.get", "Q#get"],
  ["GP28 filter_map", Q.("[1].filter_map { |x| c ? \"s\" : p }"), "Q.new.get", "Q#get"],
  ["GP29 loop", Q.("n = 0\nloop { n += 1; raise StopIteration, \"s\" if n > 1 }"), "Q.new.get", "Q#get"],
  ["GP30 catch", Q.("catch(:t) { 1 }"), "Q.new.get", "Q#get"],
  ["GP31 dig in a hash", Q.("{ a: { b: 1 } }.then { |h| h.dig(:a, :b) }"), "Q.new.get", "Q#get"],
  ["GP32 reduce of a union", Q.("[1, \"s\"].reduce { |a, x| c ? a : x }"), "Q.new.get", "Q#get"]
]
