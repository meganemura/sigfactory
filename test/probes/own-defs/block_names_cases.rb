# frozen_string_literal: true

# A def in a block may stand on an object of any class, so the variables it
# changes are changed in each. The ones it does not reach are not.
HOLDS = ->(k, more = "") { "class #{k}\n  def initialize = @kept = [1]\n  def last = @kept.last\n#{more}end\n" }
GOES = {
  "class_eval" => ["KK.class_eval do\n  def spoil = @kept << \"x\"\nend", "q = KK.new"],
  "class_eval, by another variable" => ["KK.class_eval do\n  def spoil\n    @other = @kept\n    @other << \"x\"\n  end\nend", "q = KK.new"],
  "class_eval, by a local" => ["KK.class_eval do\n  def spoil\n    l = @kept\n    l << \"x\"\n  end\nend", "q = KK.new"],
  "class_eval, by a method" => ["KK.class_eval do\n  def spoil = kept_row << \"x\"\nend", "q = KK.new"],
  "class_eval, by a name" => ["KK.class_eval do\n  def spoil(n = [\"@kept\"].first) = instance_variable_get(n) << \"x\"\nend", "q = KK.new"],
  "class_eval, by a send of two" => ["KK.class_eval do\n  def spoil(n = [\"instance_variable_get\"].first) = send(n, \"@kept\") << \"x\"\nend", "q = KK.new"],
  "class_eval, handed to another def" => ["KK.class_eval do\n  def spoil = fill(@kept)\n  def fill(l) = l << \"x\"\nend", "q = KK.new"],
  "class_eval, two blocks" => ["KK.class_eval do\n  def spoil = fill(@kept)\nend\nKK.class_eval do\n  def fill(l) = l << \"x\"\nend", "q = KK.new"],
  "class_eval, handed to an object" => ["class KKFill\n  def go(l) = l << \"x\"\nend\nKK.class_eval do\n  def spoil = KKFill.new.go(@kept)\nend", "q = KK.new"],
  "a class made below" => ["KKLow = Class.new(KK) do\n  def spoil = @kept << \"x\"\nend", "q = KKLow.new"],
  "a module made" => ["KKMod = Module.new do\n  def spoil = @kept << \"x\"\nend\nKK.include(KKMod)", "q = KK.new"],
  "one object" => ["KKONE = KK.new\nKKONE.instance_eval do\n  def spoil = @kept << \"x\"\nend", "q = KKONE"],
  "one object, extended" => ["KKONE = KK.new.extend(Module.new do\n  def spoil = @kept << \"x\"\nend)", "q = KKONE"],
  "a def in a def" => ["class KK\n  def make\n    def spoil = @kept << \"x\"\n  end\nend", "q = KK.new; q.make"],
  "stored elsewhere" => ["KK.class_eval do\n  def spoil\n    $kk_rows = @kept\n    $kk_rows << \"x\"\n  end\nend", "q = KK.new"]
}.freeze
CASES = GOES.each_with_index.map do |(name, (more, make)), i|
  k = "Bn#{i}"
  [name, HOLDS.(k, more.include?("kept_row") ? "  private def kept_row = @kept\n" : "") + more.gsub("KK", k).gsub("$kk", "$bn#{i}") + "\n", "#{make.gsub("KK", k)}; q.spoil; q.last", "#{k}#last"]
end.push(
  ["right: another class's variable", "#{HOLDS.("BnR")}BnOther = Class.new do\n  def initialize = @rows = []\n  def fill = @rows << \"x\"\nend\n", "q = BnR.new; BnOther.new.fill; q.last", "BnR#last"],
  ["right: a def that changes nothing", "#{HOLDS.("BnS")}BnS.class_eval do\n  def first = @kept.first\nend\n", "q = BnS.new; q.first; q.last", "BnS#last"]
).freeze
