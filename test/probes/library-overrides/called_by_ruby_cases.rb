# frozen_string_literal: true

# An override of a library's method that Ruby or the library calls itself:
# what comes back has to hold whatever the override gives.
CASES = [
  ["sorted by its own order", "class Id\n  def <=>(other) = nil\nend\nclass Go\n  def go = (Id.new <=> 1)\nend\n", "Go.new.go", "::Go#go"],
  ["Comparable over its own order", "class Id\n  include Comparable\n  def <=>(other) = 0\n  def clamp(a, b) = :c\n  def label = clamp(1, 2)\nend\n", "Id.new.label", "::Id#label"],
  ["an Enumerable's to_a over each", "class Docs\n  include Enumerable\n  def each\n    yield 1\n    :done\n  end\n  def label = each { |x| x }\n  def list = map { |x| x }\n  def one = to_a.first\nend\n", "Docs.new.one", "::Docs#one"],
  ["each's own value", "class Docs\n  include Enumerable\n  def each\n    yield 1\n    :done\n  end\n  def label = each { |x| x }\nend\n", "Docs.new.label", "::Docs#label"],
  ["coerce", "class Id\n  def coerce(other) = [\"a\", \"b\"]\nend\nclass Go\n  def go = 1 + Id.new\nend\n", "Go.new.go", "::Go#go"],
  ["an integer's plus on its own class", "class Id\n  def coerce(other) = [Id.new, self]\n  def +(other) = :sum\nend\nclass Go\n  def go = (1 + Id.new)\nend\n", "Go.new.go", "::Go#go"],
  ["to_str in a join", "class Id\n  def to_str = \"x\"\n  def to_s = :id\nend\nclass Go\n  def go = [Id.new].join\nend\n", "Go.new.go", "::Go#go"],
  ["a list's own to_a", "class Rows < Array\n  def map = :rows\n  def label = map { |x| x }\n  def flat = flat_map { |x| [x] }\nend\n", "Rows.new([1]).label", "::Rows#label"],
  ["a hash's own index", "class Bag < Hash\n  def [](key) = :none\n  def label = self[1]\n  def far = fetch(1, 2)\nend\n", "Bag.new.label", "::Bag#label"],
  ["a hash's index on a union", "class Bag < Hash\n  def [](key) = :none\nend\nclass Go\n  def go(x) = (x ? Bag.new : { 1 => 2 })[1]\nend\n", "Go.new.go(true)", "::Go#go"],
  ["a string's own length", "class Name < String\n  def length = nil\n  def label = length\nend\n", "Name.new(\"a\").label", "::Name#label"],
  ["a string's own case", "class Name < String\n  def upcase = :up\nend\nclass Go\n  def go = [Name.new(\"a\")].map(&:upcase).first\nend\n", "Go.new.go", "::Go#go"],
  ["an error's full message", "class Broken < StandardError\n  def to_s = :x\n  def label = message\nend\n", "Broken.new.label", "::Broken#label"],
  ["inspect in p", "class Id\n  def inspect = \"id\"\n  def label = p(self)\nend\n", "Id.new.label.class.name", "::Id#label"],
  ["an own instance_of in a case", "class Id\n  def ===(other) = :yes\n  def label(x) = (case x when self then 1 else \"s\" end)\nend\n", "Id.new.label(3)", "::Id#label"],
  ["not of its own", "class Id\n  def ! = :no\n  def label = !self\nend\n", "Id.new.label", "::Id#label"],
  ["a method_missing", "class Id\n  def method_missing(name, *) = 1\n  def respond_to_missing?(*) = true\n  def label = method_missing(:x)\nend\n", "Id.new.label", "::Id#label"],
  ["a dup of its own on a class", "class Id\n  def self.name = :id\n  def label = self.class.name\nend\n", "Id.new.label", "::Id#label"],
  ["a class below's name", "class Id\n  def label = self.class.name\nend\nclass Sub < Id\n  def self.name = :sub\nend\n", "Sub.new.label", "::Id#label"],
  ["a tap", "class Id\n  def tap = 3\n  def label = tap { 1 }\nend\n", "Id.new.label", "::Id#label"],
  ["itself", "class Id\n  def itself = 3\n  def label = itself\n  def far = [self].map(&:itself).first\nend\n", "Id.new.far", "::Id#far"],
  ["hash keys", "class Id\n  def to_h = { a: 1 }\n  def to_hash = { b: 2 }\n  def go(**o) = o\n  def label = go(**self).keys.first\nend\n", "Id.new.label", "::Id#label"],
].freeze
