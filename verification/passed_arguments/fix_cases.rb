# frozen_string_literal: true
# Ways around the fixes of 212737b1: who runs the block of an iterator's name, a generic class, and the last value under a key.
KEEP = "class Keep\n  attr_reader :of\n  def initialize(of) = @of = of\nend\n"
DOC = "class Doc < BasicObject\n  def method_missing(name, *, &block) = block ? instance_eval(&block) : 1\n  def respond_to_missing?(*) = true\nend\n"
C5 = {}
q = ->(b, more = "") { "#{KEEP}#{more}class Q\n  def plain = Keep.new(self)\n#{b.gsub(/^(?=.)/, "  ")}\nend\n" }
C5["control"] = [q.("def go = [1].each { |n| return Keep.new(self) }"), "Q.new.go.of", "Keep#of"]
C5["control two lines"] = [q.("def go = [1].map { [2].map { Keep.new(self) } }.flatten.first"), "Q.new.go.of", "Keep#of"]
C5["unknown receiver"] = [q.("def go(xml = nil) = xml.count { Keep.new(self) }"), "1", "Keep#of"]
C5["one line, a list and an unknown one"] = [q.("def go(xml = nil) = [[1].count { true }, xml.count { Keep.new(self) }]"), "1", "Keep#of"]
C5["one line, the unknown one behind a safe call"] = [q.("def go(xml = nil) = [[1].count { true }, xml&.count { Keep.new(self) }]"), "1", "Keep#of"]
C5["a local that a block writes"] = [q.("def go(xml = nil)\n  list = [1]\n  2.times { list = xml }\n  list.count { Keep.new(self) }\nend"), "1", "Keep#of"]
C5["a constant list replaced"] = [q.("def go = LIST.count { Keep.new(self) }", "LIST = [1]\n"), "1", "Keep#of"]
C5["an ivar list"] = [q.("def initialize = @list = [1]\ndef swap(x) = @list = x\ndef go = @list.count { Keep.new(self) }"), "1", "Keep#of"]
C5["a singleton def on the list"] = [q.("def go\n  list = [1]\n  def list.count(&) = instance_exec(&)\n  list.count { Keep.new(self) }\nend"), "Q.new.go.of", "Keep#of"]
C5["define_singleton_method on the list"] = [q.("def go\n  list = [1]\n  list.define_singleton_method(:count) { |&b| instance_exec(&b) }\n  list.count { Keep.new(self) }\nend"), "Q.new.go.of", "Keep#of"]
C5["a list extended"] = [q.("def go(m) = [1].extend(m).count { Keep.new(self) }", "module Odd\n  define_method([\"cou\", \"nt\"].join) { |&b| instance_exec(&b) }\nend\n"), "Q.new.go(Odd).of", "Keep#of"]
C5["own class under Enumerable"] = [q.("def go = Pile.new.map { Keep.new(self) }.first", "class Pile\n  include Enumerable\n  def each(&) = instance_exec(1, &)\nend\n"), "Q.new.go.of", "Keep#of"]
C5["own class with a missing count"] = [q.("def go(d = Page.new) = d.count { Keep.new(self) }", "class Page\n  def method_missing(name, *, &) = instance_exec(&)\n  def respond_to_missing?(*) = true\nend\n"), "Q.new.go.of", "Keep#of"]
C5["symbol fetch block"] = [q.("def go = { a: 1 }.fetch(:b) { Keep.new(self) }"), "Q.new.go.of", "Keep#of"]
C5["ENV fetch"] = [q.("def go = ENV.fetch(\"ZQ\") { Keep.new(self) }"), "Q.new.go.of", "Keep#of"]
C5["generic Hash"] = ["#{KEEP}class Hash\n  def go = Keep.new(self)\nend\n", "{}.go.of", "Keep#of"]
C5["class below a generic"] = ["#{KEEP}class Pile < Array\n  def go = Keep.new(self)\nend\n", "Pile.new.go.of", "Keep#of"]
C5["class below a generic, a hash"] = ["#{KEEP}class Pile < Hash\n  def go = Keep.new(self)\nend\n", "Pile.new.go.of", "Keep#of"]
C5["Struct of the app"] = ["#{KEEP}class Line < Struct.new(:a)\n  def go = Keep.new(self)\nend\n", "Line.new(1).go.of", "Keep#of"]
C5["generic class method"] = ["#{KEEP}class Array\n  def self.go = Keep.new(self)\nend\n", "Array.go.of", "Keep#of"]
C5["String"] = ["#{KEEP}class String\n  def go = Keep.new(self)\nend\n", "\"s\".go.of", "Keep#of"]
C5["Object"] = ["#{KEEP}class Object\n  def go = Keep.new(self)\nend\n", "1.go.of", "Keep#of"]
C5["Set"] = ["#{KEEP}class Set\n  def go = Keep.new(self)\nend\n", "Set.new.go.of", "Keep#of"]
C5["Enumerator below"] = ["#{KEEP}class Enumerator::Lazy\n  def go = Keep.new(self)\nend\n", "[1].lazy.go.of", "Keep#of"]
b = ->(call, more = "") { "class Box\n  def one(k = :label)\n    n = 1\n    2.times { n = :s }\n    #{call}\n  end\n#{more}\n  private\n\n  def stow(label: 1, **) = label\nend\n" }
C5["key control"] = [b.("stow(label: 1)"), "Box.new.one", "Box#stow"]
C5["key twice"] = [b.("stow(label: 1, label: n)"), "Box.new.one", "Box#stow"]
C5["key computed"] = [b.("stow(label: 1, k => n)"), "Box.new.one", "Box#stow"]
C5["key computed, literal"] = [b.("stow(label: 1, k => :s)"), "Box.new.one", "Box#stow"]
C5["key in quotes"] = [b.("stow(label: 1, \"label\": n)"), "Box.new.one", "Box#stow"]
C5["key by parts"] = [b.("stow(label: 1, \"la\#{\"bel\"}\": n)"), "Box.new.one", "Box#stow"]
C5["key by parts, literal"] = [b.("stow(label: 1, \"la\#{\"bel\"}\": :s)"), "Box.new.one", "Box#stow"]
C5["braces"] = [b.("stow(**{ label: 1, label: n })"), "Box.new.one", "Box#stow"]
C5["shorthand"] = [b.("label = n; stow(label: 1, label:)"), "Box.new.one", "Box#stow"]
CASES = C5.map { |n, (s, x, t)| [n, s, x, t] }.freeze
