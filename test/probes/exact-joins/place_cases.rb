# [name, source, run-time expression, target]: the places a join can stand in
# that are no exit of the method: an element, a receiver, an argument, a
# lambda.
F = ->(body) { "class Q\n  def get(c = false, p = :kept)\n#{body.gsub(/^/, "    ")}\n  end\n  def same(v) = v\nend\n" }
CASES = [
  ["BF1 an array literal", F.("[c ? \"s\" : p].first"), "Q.new.get", "Q#get"],
  ["BF2 a parenthesized if as receiver", F.("(c ? \"s\" : p).itself"), "Q.new.get", "Q#get"],
  ["BF3 fetch default argument", F.("{ a: \"s\" }.fetch(:b, c ? \"s\" : p)"), "Q.new.get", "Q#get"],
  ["BF4 or as receiver", F.("((c ? \"s\" : nil) || p).itself"), "Q.new.get", "Q#get"],
  ["BF5 the argument of an own method", F.("same(c ? \"s\" : p)"), "Q.new.get", "Q#get"],
  ["BF6 a lambda's result", F.("-> { c ? \"s\" : p }.call"), "Q.new.get", "Q#get"],
  ["BF7 a proc called by yield_self", F.("1.yield_self { c ? \"s\" : p }"), "Q.new.get", "Q#get"],
  ["BF8 array of arrays", F.("[[c ? \"s\" : p]].first"), "Q.new.get", "Q#get"],
  ["BF9 a local array", F.("y = [c ? \"s\" : p]\ny.first"), "Q.new.get", "Q#get"],
  ["BF10 array elements, one untyped", F.("[\"s\", p].last"), "Q.new.get", "Q#get"],
  ["BF11 a returned array, one untyped", F.("[\"s\", p]"), "Q.new.get", "Q#get"],
  ["BF12 a returned array of an if", F.("[c ? \"s\" : p]"), "Q.new.get", "Q#get"],
  ["BF13 array plus", F.("[\"s\"] + [p]"), "Q.new.get", "Q#get"],
  ["BF14 range", F.("[*[c ? \"s\" : p]]"), "Q.new.get", "Q#get"],
  ["BF15 a zip", F.("[1].zip([c ? \"s\" : p]).last"), "Q.new.get", "Q#get"],
  ["BF16 next in a map", F.("[1].map { |x| next p unless c; \"s\" }.first"), "Q.new.get", "Q#get"],
  ["BF17 a when with several", F.("[1].map { |x| if x == 2 then \"s\" elsif x == 3 then 1 else p end }.first"), "Q.new.get", "Q#get"],
  ["BF18 a string built from it", F.("\"\#{c ? :s : p}\""), "Q.new.get", "Q#get"],
  ["BF19 nil? of it", F.("(c ? \"s\" : p).nil?"), "Q.new.get", "Q#get"],
  ["BF20 to_s of it", F.("(c ? \"s\" : p).to_s"), "Q.new.get", "Q#get"],
  ["BF21 size of the map", F.("[1].map { |x| c ? \"s\" : p }.size"), "Q.new.get", "Q#get"],
  ["BF22 a string method, another class", "class Loud\n  def upcase = :kept\nend\nclass Q\n  def get(c = false, p = Loud.new)\n    (c ? \"s\" : p).upcase\n  end\nend\n", "Q.new.get", "Q#get"],
  ["BF23 a string method in a block chain", "class Loud\n  def upcase = :kept\nend\nclass Q\n  def get(c = false, p = Loud.new)\n    [1].map { |x| c ? \"s\" : p }.map(&:upcase)\n  end\nend\n", "Q.new.get", "Q#get"]
]
