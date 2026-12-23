# [name, source, run-time expression, target]: such a call's result as it goes
# on, to a local, a variable, a parameter, or the next call.
B = ->(body) { "class Q\n  def get(c = false, p = :kept)\n#{body.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["BM1 a local takes a block's partly untyped value", B.("y = 1.then { |x| c ? \"s\" : p }\ny"), "Q.new.get", "Q#get"],
  ["BM2 first of a map", B.("[1].map { |x| c ? \"s\" : p }.first"), "Q.new.get", "Q#get"],
  ["BM3 a local takes a map", B.("y = [1].map { |x| c ? \"s\" : p }\ny"), "Q.new.get", "Q#get"],
  ["BM4 a local takes a map, first", B.("y = [1].map { |x| c ? \"s\" : p }\ny.first"), "Q.new.get", "Q#get"],
  ["BM5 to_h then values", B.("[1].to_h { |x| [x, c ? \"s\" : p] }.values"), "Q.new.get", "Q#get"],
  ["BM6 filter_map last", B.("[1].filter_map { |x| c ? \"s\" : p }.last"), "Q.new.get", "Q#get"],
  ["BM7 nested then, with a call after", B.("1.then { |x| 2.then { |z| c ? \"s\" : p } }.itself"), "Q.new.get", "Q#get"],
  ["BM8 the block's array", B.("[1].map { |x| [c ? \"s\" : p] }.first"), "Q.new.get", "Q#get"],
  ["BM9 an instance variable takes it", "class Q\n  def get(c = false, p = :kept)\n    @y = [1].map { |x| c ? \"s\" : p }.first\n    @y\n  end\nend\n", "Q.new.get", "Q#get"],
  ["BM10 a parameter takes it", "class Q\n  def get(c = false, p = :kept)\n    pass([1].map { |x| c ? \"s\" : p }.first)\n  end\n\n  private\n\n  def pass(v) = v\nend\n", "Q.new.get", "Q#get"],
  ["BM11 sort_by keeps", B.("[p].sort_by { |x| c ? 1 : 2 }.first"), "Q.new.get", "Q#get"],
  ["BM12 case in map", B.("[1].map { |x| case x when 2 then \"s\" else p end }.first"), "Q.new.get", "Q#get"],
  ["BM13 Hash transform_values", B.("{ a: 1 }.transform_values { |x| c ? \"s\" : p }.values.first"), "Q.new.get", "Q#get"],
  ["BM14 flat_map", B.("[1].flat_map { |x| c ? [\"s\"] : [p] }.first"), "Q.new.get", "Q#get"],
  ["BM15 begin in map", B.("[1].map { |x| begin; Integer(\"x\"); rescue ArgumentError; p; end }.first"), "Q.new.get", "Q#get"],
  ["BM16 control", B.("[1].map { |x| c ? \"s\" : \"t\" }.first"), "Q.new.get", "Q#get"]
]
