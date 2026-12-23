# frozen_string_literal: true

# Run with --env SIGFACTORY_SELF_RESULTS=1, and without it: a def that gives its own object is typed as
# self. The first cases must keep a type that holds; in the rest, the checkers' word self would mean
# another object: a block that runs on another self reads a local, or a return stands in a block.
S = "class Sub < Q\n  def own = 5\nend\n"
O = "class Other\n  def run(&) = instance_eval(&)\n  def way = 1\nend\n"
CASES = [
 ["self", "class Q\n  def go = self\nend\n#{S}", "Sub.new.go", "Q#go"],
 ["a caller below", "class Q\n  def go = self\nend\n#{S}class Z\n  def run = Sub.new.go.own\nend\n", "Z.new.run", "Z#run"],
 ["or nil", "class Q\n  def go(x) = x ? self : nil\nend\n", "Q.new.go(nil)", "Q#go"],
 ["tap", "class Q\n  def go = tap { 1 }\n  def on = go\nend\n", "Q.new.on", "Q#on"],
 ["module", "module M\n  def go = self\nend\nclass Q\n  include M\n  def up = go\nend\n", "Q.new.up", "Q#up"],
 ["class", "class Q\n  def self.go = self\n  def self.up = go\nend\n", "Q.up", "Q.up"],
 ["a class made of it", "class Q\n  def self.go = self\nend\n#{S}class Z\n  def run = Sub.go.new.own\nend\n", "Z.new.run", "Z#run"],
 ["a return in a block", "#{O}class Q\n  def go\n    Other.new.run { return self }\n    self\n  end\nend\n", "Q.new.go", "Q#go"],
 ["a list returned in a block", "#{O}class Q\n  def go\n    Other.new.run { return [self] }\n    [self]\n  end\nend\n", "Q.new.go", "Q#go"],
 ["go returned in a block", "#{O}class Q\n  def go = self\n  def to\n    Other.new.run { return go }\n    self\n  end\nend\nclass Other\n  def go = self\nend\n", "Q.new.to", "Q#to"],
 ["me = go", "#{O}class Q\n  def go = self\n  def to\n    me = go\n    v = Other.new.instance_eval { me }\n    v\n  end\nend\n", "Q.new.to", "Q#to"],
 ["a tap parameter", "#{O}class Q\n  def to\n    v = nil\n    v = tap { |me| Other.new.instance_eval { me } }\n    v\n  end\nend\n", "Q.new.to", "Q#to"],
 ["then's parameter", "#{O}class Q\n  def to\n    v = self.then { |me| Other.new.instance_eval { me } }\n    v\n  end\nend\n", "Q.new.to", "Q#to"],
 ["a family", "class Q\n  def go = self\nend\nclass Sub < Q\n  def go = self\nend\n", "Sub.new.go", "Q#go"],
 ["a family that differs", "class Q\n  def go = self\nend\nclass Sub < Q\n  def go = 5\nend\n", "Sub.new.go", "Q#go"],
 ["its list to a private method", "class Q\n  def go = give([self])\n  private def give(a) = a\nend\n", "Q.new.go", "Q#go"],
 ["its list to new", "class P\n  def initialize(a)\n    @a = a\n  end\n  def a = @a\nend\nclass Q\n  def go = P.new([self])\nend\n", "Q.new.go.a", "P#a"],
 ["alias", "class Q\n  def go = self\n  alias up go\nend\n", "Q.new.up", "Q#up"],
 ["Array opened", "class Array\n  def filled(x) = push(x)\nend\nclass Q\n  def go = [\"a\"].filled(0)\nend\n", "Q.new.go", "Q#go"],
 ["below Array", "class L < Array\n  def filled(x) = push(x)\nend\nclass Q\n  def go = L.new.filled(0)\nend\n", "Q.new.go", "Q#go"],
 ["one object", "class Q\n  def go = self\nend\nclass Z\n  def run\n    q = Q.new\n    def q.go = 5\n    q.go\n  end\nend\n", "Z.new.run", "Z#run"],
 ["dup", "class Q\n  def go = dup\nend\n#{S}", "Sub.new.go", "Q#go"],
 ["a memo", "class Q\n  def go = @go ||= self\nend\n", "Q.new.go", "Q#go"],
 ["bind_call", "class Q\n  def go = self\nend\n#{S}class Z\n  def run = Q.instance_method(:go).bind_call(Sub.new)\nend\n", "Z.new.run", "Z#run"],
  ["read in a block with another self", "#{O}class Q\n  def way = \"up\"\n  def to\n    me = self\n    Other.new.instance_eval { me.way }\n  end\nend\n", "Q.new.to", "Q#to"],
  ["a list read in define_method", "#{O}class Q\n  def to\n    list = [self]\n    Other.define_method(:kept) { list }\n    Other.new.kept\n  end\n  def on = to\nend\n", "Q.new.on", "Q#on"],
  ["a method of the project with self in its signature", {"probe.rb" => "class Other\n  def on(&) = instance_eval(&)\nend\nclass Q\n  def to\n    me = self\n    v = Other.new.on { me }\n    v\n  end\nend\n", "sig/other.rbs" => "class Other\n  def on: [T] () { () [self: Other] -> T } -> T\nend\n"}, "Q.new.to", "Q#to"]
].freeze
