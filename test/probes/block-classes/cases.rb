# frozen_string_literal: true

# A def in a class that a block opens, or in the block of a Data or a Struct
# class. The type has to hold also where the block did not run, ran on another
# class, or where another body stands under the name.
# shop_cases.rb holds the cases of an app that ran the block.
ON = "module Later\n  def self.run = yield\nend\n"
CASES = [
  ["never run, the class is there", "#{ON}class Box\nend\nmodule Later\n  def self.skip = nil\nend\nLater.skip do\n  class Box\n    def to_s = :box\n  end\nend\n", "Box.new.to_s", "::Box#to_s"],
  ["never run, a class above answers", "class Base\n  def title = :base\nend\nclass Box < Base\nend\n[].each do\n  class Box\n    def title = \"t\"\n    def two = title\n  end\nend\nclass Go\n  def go = Box.new.title\nend\n", "Go.new.go", "::Go#go"],
  ["never run, a constant made another way", "class Base\n  def title = :base\nend\nBox = Class.new(Base)\n[].each do\n  class Box\n    def title = \"t\"\n  end\nend\nclass Go\n  def go = Box.new.title\nend\n", "Go.new.go", "::Go#go"],
  ["never run, made by const_set", "class Base\n  def title = :base\nend\nObject.const_set(:Box, Class.new(Base))\n[].each do\n  class Box\n    def title = \"t\"\n  end\nend\nclass Go\n  def go = Box.new.title\nend\n", "Go.new.go", "::Go#go"],
  ["never run, made by a computed const_set", "class Base\n  def title = :base\nend\n%w[Box].each { |n| Object.const_set(n, Class.new(Base)) }\n[].each do\n  class Box\n    def title = \"t\"\n  end\nend\nclass Go\n  def go = Box.new.title\nend\n", "Go.new.go", "::Go#go"],
  ["never run, made by a string", "class Base\n  def title = :base\nend\neval(\"class Box < Base; end\")\n[].each do\n  class Box\n    def title = \"t\"\n  end\nend\nclass Go\n  def go = Box.new.title\nend\n", "Go.new.go", "::Go#go"],
  ["never run, a class of Ruby's", "[].each do\n  class String\n    def to_s = :mine\n  end\nend\nclass Go\n  def go = \"a\".to_s\nend\n", "Go.new.go", "::Go#go"],
  ["a superclass the block holds", "class A\n  def title = \"t\"\n  def label = title\nend\n[A].each do |k|\n  class Box < A\n    def title = 1\n  end\nend\n", "Box.new.label", "::A#label"],
  ["a Data class", "Point = Data.define(:x) do\n  def title = \"t\"\nend\n", "Point.new(1).title", "::Point#title"],
  ["a Struct class", "Point = Struct.new(:x) do\n  def title = \"t\"\nend\n", "Point.new(1).title", "::Point#title"],
  ["a Struct member it replaces", "Point = Struct.new(:x) do\n  def x = \"t\"\nend\n", "Point.new(1).x", "::Point#x"],
  ["a Data class read through itself", "Point = Data.define(:x) do\n  def title = \"t\"\n  def label = title\nend\nclass Go\n  def go = Class.new(Point) { def title = 1 }.new(x: 1).label\nend\n", "Go.new.go", "::Point#label"],
  ["a Data class opened again", "Point = Data.define(:x) do\n  def title = \"t\"\nend\nclass Point\n  def title = 1\nend\n", "Point.new(1).title", "::Point#title"],
  ["a Data of the project's own", "module Shop\n  class Data\n    def self.define(*) = new\n    def title = 1\n  end\n  Point = Data.define(:x) do\n    def title = \"t\"\n  end\nend\n", "Shop::Point.title", "::Shop::Point#title"],
  ["a Data class in a condition", "class Base\n  def title = 1\nend\nif [].any?\n  Point = Data.define(:x) do\n    def title = \"t\"\n  end\nelse\n  Point = Base\nend\nclass Go\n  def go = Point.new.title\nend\n", "Go.new.go", "::Go#go"]
].freeze
