# frozen_string_literal: true

# A library that no signature declares and that builds an object of the app's class (rules G6 and
# G7). In the form of bin/probe; PART picks a third.
BOX = "class Box\n  def initialize(held) = @held = held\n  def held = @held\nend\nclass Maker\n  def make = Box.new(\"a\")\n"
KEPT = "Maker.new.make.held"
OTHER = "Maker.new.other.held"
G = "module Gone; end; Gone::Tool = Module.new { def self.build(kind) = (kind.is_a?(Class) ? kind : Object.const_get(kind.to_s.capitalize)).new(1); def self.call(make) = make.call(1); def self.take(&make) = make.call(1); singleton_class.attr_accessor(:kind); def self.go = kind.new(1); def make_one = new(1); def self.last(base) = base.subclasses.last.new(1) }; "
D = "#{BOX}  def other = %s\nend\n%s"
F = {
 "a string that names it" => ["Gone::Tool.build(\"box\")", ""], "a symbol that names it" => ["Gone::Tool.build(:box)", ""],
 "its new as an object" => ["Gone::Tool.call(Box.method(:new))", ""], "its new as a block" => ["Gone::Tool.take(&Box.method(:new))", ""],
 "a block that builds" => ["Gone::Tool.take { Box.new(_1) }", ""],
 "a writer of the gem" => ["(Gone::Tool.kind = Box; Gone::Tool.go)", ""], "a module that extends it" => ["Box.extend(Gone::Tool).make_one", ""],
 "a module extended in the body" => ["Box.make_one", "class Box\n  extend Gone::Tool\nend\n"],
 "a constant kept" => ["Gone::Tool.build(KIND)", "class Maker\n  KIND = Box\nend\n"],
 "a class kept in an instance variable" => ["(@kind = Box; Gone::Tool.build(@kind))", ""],
 "a hash that keeps it" => ["Gone::Tool.build(KINDS.fetch(:a))", "class Maker\n  KINDS = { a: Box }.freeze\nend\n"],
 "a class made below in a call" => ["Gone::Tool.build(Class.new(Box))", ""],
 "found by its superclass" => ["Gone::Tool.last(Object)", ""],
 "an object's class" => ["Gone::Tool.build(Box.new(\"b\").class)", ""], "an object's dup" => ["Gone::Tool.build(Box.new(\"b\").singleton_class.superclass)", ""],
 "inside an interpolated name" => ["Gone::Tool.build(\"b\#{\"ox\"}\")", ""],
}
CS = F.map { |n, (o, a)| [n, format(D, o, a), "#{G}#{OTHER}", "Box#held"] }
P = ENV["PART"]&.to_i
CASES = CS.each_slice(6).to_a.then { P ? _1.fetch(P, []) : CS }
