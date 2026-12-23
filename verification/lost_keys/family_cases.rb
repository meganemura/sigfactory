# Methods whose value comes from a method of the family that gives a hash with lost keys, and other values that such
# a method can give. Run: bin/probe --env SIGFACTORY_LOST_KEYS=1 family_cases.rb
ROW = "{ a: 1 }.merge(b: \"x\")"
row = "def row_held = #{ROW}"
CASES = [
  ["control of a caller", "class Desk\n  #{row}\n  def go = row_held\nend\n", "Desk.new.go", "Desk#go"],
  ["family of two", "class Desk\n  #{row}\nend\nclass Low < Desk\n  def row_held = { c: 1 }.merge(d: :x)\nend\n", "Low.new.row_held", "Desk#row_held"],
  ["family of two with nil below", "class Desk\n  #{row}\nend\nclass Low < Desk\n  def row_held(all = nil)\n    #{ROW} if all\n  end\nend\n", "Low.new.row_held", "Desk#row_held"],
  ["a call through the module", "module Loud\n  #{row}\n  def go = row_held\nend\nclass Low\n  include Loud\n  def row_held = :odd\nend\n", "Low.new.go", "Loud#go"],
  ["a call through the class above", "class Desk\n  #{row}\n  def go = row_held\nend\nclass Low < Desk\n  def row_held = :odd\nend\n", "Low.new.go", "Desk#go"],
  ["a class beside in the module", "module Loud\n  def row_held = :odd\nend\nclass Desk\n  #{row}\n  def go = row_held\nend\nclass Low < Desk\n  prepend Loud\nend\n", "Low.new.go", "Desk#go"],
  ["rest keys", "class Desk\n  def row_held(**rest) = { a: 1 }.merge(rest)\nend\n", "Desk.new.row_held(**{ \"x\" => 1 })", "Desk#row_held"],
  ["changed after it is given", "class Desk\n  def row_held\n    all = #{ROW}\n    all.default = :x\n    all[\"k\"] = nil\n    all\n  end\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["bang method that gives nil", "class Desk\n  def row_held = #{ROW}.compact!\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["reject! that gives nil", "class Desk\n  def row_held = #{ROW}.reject! { false }\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["merge! with a block", "class Desk\n  def row_held = #{ROW}.merge!(a: 2) { |*| :odd }\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["loop with a break", "class Desk\n  def row_held\n    loop { break :odd }\n    #{ROW}\n  end\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["catch and throw", "class Desk\n  def row_held = catch(:done) { throw :done, :odd if self; #{ROW} }\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["reduce", "class Desk\n  def row_held = [1].reduce({ a: 1 }) { |all, n| all.merge(b: \"x\") && :odd }\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["each_with_object", "class Desk\n  def row_held = [1].each_with_object({ a: \"x\" }) { |n, all| all[:b] = n.to_s }\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["freeze and dup", "class Desk\n  def row_held = #{ROW}.freeze.dup\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["another module's row in a union", "class Desk\n  def row_held = rand > 2 ? #{ROW} : [[:a, 1]].to_h.to_a\nend\n", "Desk.new.row_held", "Desk#row_held"],
  ["a call that hands on its keys", "class Desk\n  #{row}\n  def go = take(**row_held)\n  def take(a:, b:) = b\nend\n", "Desk.new.go", "Desk#go"]
].freeze
