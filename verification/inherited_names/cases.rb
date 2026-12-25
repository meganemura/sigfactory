# frozen_string_literal: true

# A module or a superclass that Ruby finds through the ancestors, by ways other than the plain name, and modules that stand above every class.
FILL = "def fill\n      @x = 's'\n      nil\n    end"
KEEPS = "module Keeps\n    #{FILL}\n  end"
SHELF = "class Shelf\n  #{KEEPS}\nend\n"
BODY = "\n  def set\n    @x = 1\n    nil\n  end\n  def got = @x\nend\n"
READ = "q = Q.new; q.set; q.fill; q.got"
found = [
  ["control, no module", "class Q#{BODY}", "q = Q.new; q.set; q.got"],
  ["self::", "#{SHELF}class Q < Shelf\n  include self::Keeps#{BODY}"],
  ["const_get on self", "#{SHELF}class Q < Shelf\n  include const_get(:Keeps)#{BODY}"],
  ["const_get of a path", "#{SHELF}class Q < Shelf\n  include Object.const_get('Shelf::Keeps')#{BODY}"],
  ["superclass::", "#{SHELF}class Q < Shelf\n  include superclass::Keeps#{BODY}"],
  ["two in one include", "module Plain; end\n#{SHELF}class Q < Shelf\n  include Plain, Keeps#{BODY}"],
  ["a splat", "#{SHELF}class Q < Shelf\n  include(*[Keeps])#{BODY}"],
  ["a list each", "#{SHELF}class Q < Shelf\n  [Keeps].each { |m| include m }#{BODY}"],
  ["a list each with a symbol", "#{SHELF}class Q < Shelf\n  [Keeps].each(&method(:include))#{BODY}"],
  ["constants of the superclass", "#{SHELF}class Q < Shelf\n  Shelf.constants.each { |n| include Shelf.const_get(n) }#{BODY}"],
  ["a constant set by const_set", "module Zother\n  #{FILL}\nend\nclass Shelf; end\nShelf.const_set(:Keeps, Zother)\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a constant of a multiple write", "module Zother\n  #{FILL}\nend\nclass Shelf\n  Keeps, Rest = Zother, 1\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a constant by an or-write", "module Zother\n  #{FILL}\nend\nclass Shelf\n  Keeps ||= Zother\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a constant that a ternary picks", "module Zother\n  #{FILL}\nend\nmodule Zempty; end\nclass Shelf\n  Keeps = ARGV.empty? ? Zother : Zempty\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a constant from a method", "module Zother\n  #{FILL}\nend\nclass Shelf\n  def self.pick = Zother\n  Keeps = pick\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["Module.new in a constant", "class Shelf\n  Keeps = Module.new do\n    #{FILL}\n  end\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a module below, opened again", "class Shelf\n  module Keeps; end\nend\nclass Q < Shelf\n  include Keeps#{BODY}module Shelf::Keeps\n  #{FILL}\nend\n"],
  ["opened again through the class below", "class Shelf\n  module Keeps; end\nend\nclass Q < Shelf\n  include Keeps#{BODY}module Q::Keeps\n  #{FILL}\nend\n"],
  ["opened again through a constant", "class Shelf\n  module Keeps; end\nend\nclass Q < Shelf\n  include Keeps#{BODY}Zk = Shelf::Keeps\nmodule Zk\n  #{FILL}\nend\n"],
  ["module_eval through the class below", "class Shelf\n  module Keeps; end\nend\nclass Q < Shelf\n  include Keeps#{BODY}Q::Keeps.module_eval do\n  #{FILL}\nend\n"],
  ["a module in the module", "module Deep\n  #{FILL}\nend\nclass Shelf\n  module Keeps\n    include Deep\n  end\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["a module in the module, later", "module Deep\n  #{FILL}\nend\nclass Shelf\n  module Keeps; end\nend\nShelf::Keeps.include Deep\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["the class that is opened through its child", "class Shelf\n  class Row; end\nend\nclass Till < Shelf; end\nclass Q < Shelf::Row#{BODY}class Till::Row\n  #{FILL}\nend\n"],
  ["a superclass from the superclass's scope", "class Shelf\n  class Row\n    #{FILL}\n  end\nend\nclass Till < Shelf\n  Q = Class.new(Row) do#{BODY.sub(/end\n\z/, "  end")}\nend\n", "q = Till::Q.new; q.set; q.fill; q.got", "Till::Q#got"],
  ["a superclass by self::", "class Shelf\n  class Row\n    #{FILL}\n  end\nend\nclass Till < Shelf\n  class Q < self::Row#{BODY}end\n", "q = Till::Q.new; q.set; q.fill; q.got", "Till::Q#got"],
  ["in a method of the class", "#{SHELF}class Q < Shelf\n  def self.arm = include(Keeps)#{BODY}Q.arm\n"],
  ["in inherited", "#{SHELF}class Shelf\n  def self.inherited(k)\n    super\n    k.include(Keeps)\n  end\nend\nclass Q < Shelf#{BODY}"],
  ["in included of another", "#{SHELF}module Zhook\n  def self.included(k) = k.include(Shelf::Keeps)\nend\nclass Q\n  include Zhook#{BODY}"],
  ["const_missing", "module Zother\n  #{FILL}\nend\nclass Shelf\n  def self.const_missing(n) = Zother\nend\nclass Q < Shelf\n  include Keeps#{BODY}"],
  ["extend of one object", "#{SHELF}class Q < Shelf\n  def initialize = extend(Keeps)#{BODY}"],
  ["extend of one object by self.class", "#{SHELF}class Q < Shelf\n  def initialize = extend(self.class::Keeps)#{BODY}"],
  ["a refinement's import", "#{SHELF}class Q < Shelf#{BODY}Q.prepend(Q.const_get('Kee' + 'ps'))\n"]
].map { |name, code, read = READ, slot = "Q#got"| ["found: #{name}", code, read, slot] }

loud = "module Loud\n  def zt = 1\nend\n"
crate = "class Crate\n  def zt = [1]\nend\n"
above = [
  ["control, another class", "class Zc\n  include Loud\nend\n", "Zc.new.zt"],
  ["Kernel.include", "Kernel.include Loud\n"],
  ["Kernel.prepend", "Kernel.prepend Loud\n"],
  ["Object.prepend", "Object.prepend Loud\nclass Crate\n  def zt = [2]\nend\n"],
  ["Object.send", "Object.send(:include, Loud)\n"],
  ["class_eval", "Object.class_eval { include Loud }\n"],
  ["open Kernel", "module Kernel\n  include Loud\nend\nclass Object\n  include Kernel\nend\n"],
  ["ancestors last", "Crate.ancestors[1].include(Loud)\n"],
  ["Crate.superclass", "Crate.superclass.include(Loud)\n"],
  ["BasicObject", "BasicObject.include(Loud)\n"],
  ["the module of a module", "module Zm\n  include Loud\nend\nObject.include Zm\n"],
  ["self.class at the top", "self.class.include(Loud)\n"],
  ["a list", "[Object, String].each { |k| k.include(Loud) }\n"],
  ["a refinement of none", "Object.include(Object.const_get(:Loud))\n"],
  ["Comparable", "module Comparable\n  include Loud\nend\nclass Crate\n  include Comparable\nend\n"],
  ["a superclass, later", "class Zbase; end\nclass Zd < Zbase\n  def zt = [1]\nend\nZbase.include(Loud)\n", "Zd.new.zt"],
  ["an extended object's class", "Crate.singleton_class.superclass.include(Loud)\nclass Zs\n  def self.zt = [1]\nend\n", "Zs.zt"]
].map { |name, code, read = "Crate.new.zt"| ["above: #{name}", "#{loud}#{crate}#{code}", read, "Loud#zt"] }

called = [["call on self", "def zgo = zt"], ["call through a list", "def zgo = [self].map(&:zt).first"], ["call by a parameter's class", "def zgo = then { _1.zt }"]].product(
  [["Object.include", "Object.include Loud\n"], ["Kernel.include", "Kernel.include Loud\n"], ["open Object", "class Object\n  include Loud\nend\n"], ["a superclass", "class Zbase\n  include Loud\nend\nclass Zd < Zbase\n  def zt = [1]\nend\n"]]
).map do |(way, code), (place, mix)|
  read = place == "a superclass" ? "Zd.new.zgo" : "Crate.new.zgo"
  ["inner: #{way}, #{place}", "module Loud\n  def zt = 1\n  #{code}\nend\n#{crate}#{mix}", read, "Loud#zgo"]
end

folds = [["control, no write", "nil", "k"], ["inject with a block", nil, "[:zn].inject(k) { |a, b| a.attr_writer(b); a }"],
  ["inject(:sym) of three", nil, "[k, :zn, :zm].first(2).inject(:attr_writer)"], ["reduce(k, &:attr_writer)", nil, "[:zn].reduce(k, &:attr_writer)"],
  ["sum of a method", nil, "[:zn].each(&k.method(:attr_writer))"], ["each_with_object", nil, "[:zn].each_with_object(k) { |n, o| o.send(:attr_writer, n) }"],
  ["a name in a local", nil, "(m = :attr_writer; [k, :zn].reduce(m))"], ["a name in a constant", nil, "[k, :zn].reduce(ZM)"],
  ["a string", nil, "[k, :zn].reduce('attr_writer')"], ["a joined name", nil, "[k, :zn].reduce('attr_' + 'writer')"],
  ["a proc of a symbol", nil, ":attr_writer.to_proc.call(k, :zn)"], ["a proc in yield", nil, "k.then { |c| :attr_accessor.to_proc.(c, :zn) }"],
  ["a method object of instance", nil, "Module.instance_method(:attr_writer).bind_call(k, :zn)"], ["zip and each", nil, "[k].zip([:zn]).each { |c, n| c.attr_writer(n) }"],
  ["public_send of a pair", nil, "[[:attr_writer, :zn]].each { |pair| k.public_send(*pair) }"], ["a curry", nil, "k.method(:attr_writer).curry(1)[:zn]"],
  ["a lazy fold", nil, "[k, :zn].lazy.reduce(:attr_writer)"], ["an enumerator", nil, "[k, :zn].each.inject(:attr_writer)"], ["a set", nil, "Set[k, :zn].inject(:attr_writer)"], ["a hash's values", nil, "{ a: k, b: :zn }.values.reduce(:attr_writer)"],
  ["reduce by send", nil, "[k, :zn].send(:reduce, :attr_writer)"], ["reduce by a method object", nil, "[k, :zn].method(:reduce).call(:attr_writer)"], ["reduce by public_send of a list", nil, "[k, :zn].public_send(*[:inject, :attr_writer])"]
].map { |name, write, tool| ["fold: #{name}", "ZM = :attr_writer\nclass Q\n  def initialize = @zn = 1\n  def get\n    #{write || "self.zn = \"a\""}\n    @zn\n  end\nend\nmodule Tool\n  def self.on(k) = #{tool}\nend\nTool.on(Q)\n", "Q.new.get"] }

CASES = (found + above + called + folds).freeze
