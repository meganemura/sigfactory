# One method that the body of an added method calls, replaced late or on one object.
few = "  def z_first = \"abc\".first\n  def z_last = \"abc\".last(2)\n  def z_plus = [1].including(2)\n  def z_minus = [1].excluding(2)\n  def z_groups = [1, 2].in_groups_of(2)\n  def z_byte = 4.byte\n  def z_mega = 4.megabytes\n  def z_exist = Pathname.new(\"/\").existence\n  def z_tr = \"a b\".truncate(2)\n  def z_sq = \" a \".squish\n"
rows = { "String#[]" => ["String", "def [](*) = 5"], "String#gsub!" => ["String", "def dup = 5"], "Array#+" => ["Array", "def +(_) = 5"], "Array#-" => ["Array", "def -(_) = 5"], "Array#each_slice" => ["Array", "def each_slice(*) = 5"], "Integer#*" => ["Integer", "def z_nothing = 5\n  def *(_) = \"5\""], "Pathname#exist?" => ["Pathname", "def exist? = nil"] }
rows.map do |name, (owner, text)|
  ["inner #{name}", { "app/models/zfive.rb" => "module Zfive\n  #{text}\nend\n", "app/models/zlate.rb" => "class Zlate\n  def go = #{owner}.prepend(Zfive)\nend\n", "app/models/zuse.rb" => "class Zuse\n  def initialize = Zlate.new.go\n#{few}end\n" }, "Zuse"]
end + [
  ["inner, an object of its own", { "app/models/zuse.rb" => "class Zuse\n  def z_one\n    s = +\"abc\"\n    s.define_singleton_method(:[]) { |*| 5 }\n    s.first\n  end\n  def z_two\n    s = [1]\n    def s.+(_) = 5\n    s.including(2)\n  end\n  def z_first = \"abc\".first\nend\n" }, "Zuse"],
  ["inner, a class below by Class.new", { "app/models/zuse.rb" => "class Zuse\n  ZLOW = Class.new(String) { def [](*) = 5 }\n  ZARR = Class.new(Array) { def +(_) = 5 }\n  def z_one = ZLOW.new(\"abc\").first\n  def z_two = ZARR.new([1]).including(2)\n  def z_three = [ZLOW.new(\"abc\"), \"b\"].first.first\n  def z_first = \"abc\".first\nend\n" }, "Zuse"]
]
