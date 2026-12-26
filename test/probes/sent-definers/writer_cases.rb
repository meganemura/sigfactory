# frozen_string_literal: true

# A writer that a send makes, where the text does not give the definer's name.
q = "class Q\n  def initialize = @x = 1\n  def get = @x\nend\n"
z = ->(body) { "#{q}class Z\n#{body.lines.map { "  #{_1.chomp}\n" }.join}end\n" }
run = "Z.new.go; q = Q.new; q.x = 's'; q.get"

CASES = [
  ["SD1 control: no send", z.("def go = Q.name"), "Q.new.get", "Q#get"],
  ["SD2 a local", z.("def go\n  m = :attr_writer\n  Q.send(m, :x)\nend"), run, "Q#get"],
  ["SD3 a parameter", z.("def go = make(:attr_accessor)\ndef make(m) = Q.send(m, :x)"), run, "Q#get"],
  ["SD4 a pair", z.("def go = [[Q, :attr_writer]].each { |k, m| k.send(m, :x) }"), run, "Q#get"],
  ["SD5 public_send", z.("def go(m = \"attr_\#{:writer}\") = Q.public_send(m, :x)"), run, "Q#get"],
  ["SD6 a name in a string", z.("def go(m = [:attr_writer].last) = Q.send(m, \"x\")"), run, "Q#get"],
  ["SD7 a splat of names", z.("def go(m = [:attr_writer].last) = Q.send(m, *%i[x])"), run, "Q#get"],
  ["SD8 a name made of parts", z.("def go(m = [:attr_writer].last, n = \"\") = Q.send(m, :\"\#{n}x\")"), run, "Q#get"],
  ["SD9 a method object", z.("def go(m = [:attr_writer].last) = Q.method(m).call(:x)"), run, "Q#get"],
  ["SD10 __send__", z.("def go(m = [:attr_writer].last) = Q.__send__(m, :x)"), run, "Q#get"],
  ["SD11 on a subclass", "#{z.("def go(m = [:attr_writer].last) = R.send(m, :x)")}class R < Q\nend\n", "Z.new.go; q = R.new; q.x = 's'; q.get", "Q#get"],
  ["SD12 in the class itself", "class Q\n  def initialize = @x = 1\n  def get = @x\n  def self.make(m) = send(m, :x)\nend\n", "Q.make(:attr_writer); q = Q.new; q.x = 's'; q.get", "Q#get"],
  ["SD13 on the singleton class of an object", z.("def go(q, m = [:attr_writer].last) = q.singleton_class.send(m, :x)"), "q = Q.new; Z.new.go(q); q.x = 's'; q.get", "Q#get"],
  ["SD14 control: another variable", z.("def go(m = [:attr_writer].last) = Q.send(m, :y)"), "Z.new.go; Q.new.get", "Q#get"],
  ["SD15 neither the class nor the name", z.("def go = [[Q, :attr_writer, :x]].each { |k, m, n| k.send(m, n) }"), run, "Q#get"],
  ["SD16 a splat of the maker and the name", z.("def go = [[Q, :attr_writer, :x]].each { |k, *r| k.send(*r) }"), run, "Q#get"],
  ["SD17 the same through a memo", z.("def go = [[Q, :attr_writer, :x]].each { |k, m, n| k.send(m, n) }").sub("def get = @x", "def get = (@y ||= @x)"), run, "Q#get"],
  ["SD18 the same through a reader", z.("def go = [[Q, :attr_writer, :x]].each { |k, m, n| k.send(m, n) }").sub("def get = @x", "attr_reader :x\n  def get = x"), run, "Q#get"],
  ["SD19 a maker in parts", z.("def go(kind = \"writer\") = [[Q, :x]].each { |k, n| k.send(\"attr_\#{kind}\", n) }"), run, "Q#get"],
  ["SD20 control: no maker's name", z.("def go = [[Q.new, :get]].each { |k, m| k.send(m) }"), "Z.new.go; Q.new.get", "Q#get"]
].freeze
