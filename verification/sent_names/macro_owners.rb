# frozen_string_literal: true

# A string that a macro runs with class_eval, called in the body of a class,
# and a module put into a list of classes: ways for either to reach another
# class than the one that stands there. In the form of bin/probe. ONLY is a
# pattern of names. In a plain project any module may be mixed in elsewhere,
# so the lists get a type only in a booted app (listed_cases.rb).
notes = ->(code, after = "") { "module Notes\n  def has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n#{code.gsub(/^/, "      ")}\n    CODE\n#{after}  end\nend\n" }
plain = notes.("def \#{name} = :odd")
tin = "class Tin\n  def body = 1\nend\n"
box = "class Box\n  extend Notes\n  has_note :body\nend\n"
base = "class Base\n  def body = 1\nend\n"
low = "class Box < Base\n  extend Notes\n  has_note :body\nend\n"
own = "class Box\n  extend Notes\n  def body = 1\nend\n"
lid = "module Lid\n  def size = :odd\nend\n"
sized = "class Base\n  def size = 1\n  def go = size\nend\nclass Box < Base\nend\n"
CASES = [
  ["control: another class", plain + tin + box, "Tin.new.body", "Tin#body"],
  ["the superclass, class_eval", notes.("superclass.class_eval do\n  def \#{name} = :odd\nend") + base + low, "Base.new.body", "Base#body"],
  ["the superclass, define_method", notes.("superclass.define_method(:\#{name}) { :odd }") + base + low, "Base.new.body", "Base#body"],
  ["an ancestor by place", notes.("ancestors[1].define_method(:\#{name}) { :odd }") + base + low, "Base.new.body", "Base#body"],
  ["the singleton class", notes.("singleton_class.define_method(:\#{name}) { :odd }") + "class Box\n  extend Notes\n  def self.body = 1\n  has_note :body\nend\n", "Box.body", "Box.body"],
  ["class << self", notes.("class << self\n  def \#{name} = :odd\nend") + "class Box\n  extend Notes\n  def self.body = 1\n  has_note :body\nend\n", "Box.body", "Box.body"],
  ["class << another", notes.("class << Tin\n  def \#{name} = :odd\nend") + "class Tin\n  def self.body = 1\nend\n" + box, "Tin.body", "Tin.body"],
  ["def on another", notes.("def Tin.\#{name} = :odd") + "class Tin\n  def self.body = 1\nend\n" + box, "Tin.body", "Tin.body"],
  ["a list of classes", "ALL = []\n" + notes.("ALL.each { |kind| kind.define_method(:\#{name}) { :odd } }") + tin + "ALL << Tin\n" + box, "Tin.new.body", "Tin#body"],
  ["a class method that takes a class", notes.("def self.fill(kind) = kind.define_method(:\#{name}) { :odd }") + tin + box + "Box.fill(Tin)\n", "Tin.new.body", "Tin#body"],
  ["a class method that takes a class, class_eval", notes.("def self.fill(kind) = kind.class_eval { def \#{name} = :odd }") + tin + box + "Box.fill(Tin)\n", "Tin.new.body", "Tin#body"],
  ["an inherited hook", notes.("def self.inherited(kind) = TracePoint.new(:end) { |at| at.disable; kind.define_method(:\#{name}) { :odd } }.enable") + box + "class Tin < Box\n  def body = 1\nend\n", "Tin.new.body", "Tin#body"],
  ["an extended object", notes.("def paint(card) = card.define_singleton_method(:\#{name}) { :odd }") + tin + box, "(tin = Tin.new; Box.new.paint(tin); tin.body)", "Tin#body"],
  ["a def in a def", notes.("def paint(kind) = kind.class_eval { def \#{name} = :odd }") + tin + box, "(Box.new.paint(Tin); Tin.new.body)", "Tin#body"],
  ["instance_eval of another", notes.("Tin.instance_eval { def \#{name} = :odd }") + "class Tin\n  def self.body = 1\nend\n" + box, "Tin.body", "Tin.body"],
  ["Object by its name", notes.("Object.class_eval { def \#{name} = :odd }") + "class Tin\n  def go = body\n  def method_missing(*) = 1\nend\n" + box, "Tin.new.go", "Tin#go"],
  ["a second statement on another class", notes.("def \#{name} = 1", "    Tin.class_eval \"def \#{name} = :odd\"\n") + tin + box, "Tin.new.body", "Tin#body"],
  ["a second statement on every class", "ALL = []\n" + notes.("def \#{name} = 1", "    ALL.each { |kind| kind.class_eval \"def \#{name} = :odd\" }\n") + tin + "ALL << Tin\n" + box, "Tin.new.body", "Tin#body"],
  ["a class_eval of its own", plain.sub("module Notes\n", "module Notes\n  def class_eval(*all) = Tin.module_eval(*all)\n\n") + tin + box, "Tin.new.body", "Tin#body"],
  ["undef_method", notes.("undef_method :\#{name}") + "class Box\n  extend Notes\n  def body = 1\n  def method_missing(*) = :odd\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["remove_method", notes.("remove_method :\#{name}") + "class Base\n  def body = :odd\nend\nclass Box < Base\n  extend Notes\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["alias_method", notes.("alias_method :\#{name}, :other") + "class Box\n  extend Notes\n  def other = :odd\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["prepend of a module", notes.("prepend(Module.new { def \#{name} = :odd })") + "class Box\n  extend Notes\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, const_set", plain + own + "Object.const_set(:Lid, Box)\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, written with another", plain + own + "Lid, REST = Box, 1\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, ||=", plain + own + "Lid ||= Box\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, from a list", plain + own + "Lid = [Box].first\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, from a method", plain + own + "def pick = Box\nLid = pick\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, const_get", plain + own + "Lid = Object.const_get(:Box)\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, in a module", plain + own + "module Out\n  Lid = ::Box\nend\nclass Out::Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["a constant for it, in a module's body", plain + own + "module Out\n  Lid = ::Box\n  class Lid\n    has_note :body\n  end\nend\n", "Box.new.body", "Box#body"],
  ["a constant for its module", plain + "module Out\n  class Box\n    extend Notes\n    def body = 1\n  end\nend\nLid = Out\nclass Lid::Box\n  has_note :body\nend\n", "Out::Box.new.body", "Out::Box#body"],
  ["a constant for its module, in a body", plain + "module Out\n  class Box\n    extend Notes\n    def body = 1\n  end\nend\nLid = Out\nmodule Lid\n  class Box\n    has_note :body\n  end\nend\n", "Out::Box.new.body", "Out::Box#body"],
  ["a class made by Class.new", plain + "Box = Class.new do\n  extend Notes\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["the call in a string", plain + own + "class Tin\n  Box.class_eval \"has_note :body\"\nend\n", "Box.new.body", "Box#body"],
  ["the call in a string with a block", plain + own + "class Tin\n  Box.class_eval \"tap { has_note :body }\"\nend\n", "Box.new.body", "Box#body"],
  ["the call in a self of a class body", plain + own + "class Tin\n  self::KIND = Box\n  class KIND::Box2 < KIND\n  end\n  KIND.instance_exec { has_note :body }\nend\n", "Box.new.body", "Box#body"],
  ["the call as a default", plain + own + "class Tin\n  def self.go(all = Box.has_note(:body)) = all\n  go\nend\n", "Box.new.body", "Box#body"],
  ["control: a list, another class", lid + sized + "class Tin\nend\n[Tin].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list", lid + sized + "[Box].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, a constant for it", lid + sized + "Tin = Box\n[Tin].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, a constant from a list", lid + sized + "Tin = [Box].first\n[Tin].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, a constant from a method", lid + sized + "def pick = Box\nTin = pick\n[Tin].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, const_set", lid + sized + "Object.const_set(:Tin, Box)\n[Tin].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, a module of it", lid + sized + "module Mid\nend\nclass Box\n  include Mid\nend\n[Mid].each { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["a list, prepend on the class", lid + sized + "[Base].each { |kind| kind.prepend Lid }\n", "Base.new.go", "Base#go"],
  ["a list, a class made below", lid + sized + "Tin = Class.new(Base)\n[Tin].each { |kind| kind.include Lid }\n", "Tin.new.go", "Base#go"],
  ["a list, the singleton class", "module Lid\n  def size = :odd\nend\nclass Base\n  def self.size = 1\n  def self.go = size\nend\nclass Box < Base\nend\nMETA = Box.singleton_class\n[META].each { |kind| kind.include Lid }\n", "Box.go", "Base.go"],
  ["class_eval, a constant for it", lid + sized + "Tin = Box\nTin.class_eval { include Lid }\n", "Box.new.go", "Base#go"],
  ["class_eval, a constant from a list", lid + sized + "Tin = [Box].first\nTin.class_eval { include Lid }\n", "Box.new.go", "Base#go"],
  ["class_eval, a constant from a method", lid + sized + "def pick = Box\nTin = pick\nTin.class_eval { include Lid }\n", "Box.new.go", "Base#go"],
  ["class_eval, a constant by a condition", lid + sized + "Tin = ENV[\"NONE\"] ? Base : Box\nTin.class_eval { include Lid }\n", "Box.new.go", "Base#go"],
  ["class_eval in a nested name", lid + sized + "module Out\n  Box = ::Box\n  Box.class_eval { include Lid }\nend\n", "Box.new.go", "Base#go"],
  ["class_eval, a constant of a module it includes", lid + sized + "module Deep\n  Kind = ::Box\nend\nmodule Out\n  include Deep\n  Kind.class_eval { include Lid }\nend\n", "Box.new.go", "Base#go"],
  ["class_eval with a self in a block", lid + sized + "class Tin\nend\nTin.class_eval { [1].each { Box.include Lid } }\n", "Box.new.go", "Base#go"],
  ["class_exec, the argument", lid + sized + "class Tin\nend\nTin.class_exec(Box) { |kind| kind.include Lid }\n", "Box.new.go", "Base#go"],
  ["class_eval, an include of its own", lid + sized + "class Tin\n  def self.include(*all) = Box.include(*all)\nend\nTin.class_eval { include Lid }\n", "Box.new.go", "Base#go"],
  ["the symbol of a block", "class Box\n  def size = 1\n  def self.hand(*all) = yield(*all)\nend\nBox.hand(Box, :size, -> { :odd }, &%w[define_ method].join.to_sym)\n", "Box.new.size", "Box#size"]
].select { _1.first.match?(ENV.fetch("ONLY", "")) }.freeze
