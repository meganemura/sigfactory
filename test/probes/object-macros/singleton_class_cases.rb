# A macro that every object answers, called where self is a singleton class:
# it defines on the class itself the method that the class wrote before.
box = ->(inside) { "class Box\n  def self.body = 1\n  class << self\n#{inside.gsub(/^/, "    ")}\n  end\nend\n" }
plain = "class Box\n  def self.body = 1\nend\n"
CASES = [
  ["MO00 control", "class Object\n  def has_note(name) = name\nend\n" + box.("has_note :other"), "Box.body", "Box.body"],
  ["MO01 Object, define_method", "class Object\n  def has_note(name) = define_method(name) { :odd }\nend\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO02 Kernel, define_method", "module Kernel\n  def has_note(name) = define_method(name) { :odd }\nend\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO03 the top, attr_accessor", "def has_note(name) = attr_accessor(name)\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO04 the top, class_eval of a string", "def has_note(_name)\n  class_eval \"def body = :odd\"\nend\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO05 the top, a literal name", "def has_note = define_method(:body) { :odd }\n" + box.("has_note"), "Box.body", "Box.body"],
  ["MO06 the top, alias_method", "def has_note(name) = alias_method(name, :name)\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO07 a module that Object includes", "module Notes\n  def has_note(name) = define_method(name) { :odd }\nend\nclass Object\n  include Notes\nend\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO08 the top, prepend", "module Over\n  def body = :odd\nend\ndef has_note = prepend(Over)\n" + box.("has_note"), "Box.body", "Box.body"],
  ["MO09 Object, define_singleton_method", "class Object\n  def has_note(name) = define_singleton_method(name) { :odd }\nend\n" + plain + "Box.has_note(:body)\n", "Box.body", "Box.body"],
  ["MO10 Object, singleton_class", "class Object\n  def has_note(name) = singleton_class.define_method(name) { :odd }\nend\n" + plain + "Box.has_note(:body)\n", "Box.body", "Box.body"],
  ["MO11 the top, class_eval with a def", "def has_note\n  class_eval do\n    def body = :odd\n  end\nend\n" + box.("has_note"), "Box.body", "Box.body"],
  ["MO12 the top, a wrapper", "def memo(name)\n  old = instance_method(name)\n  define_method(name) { old.bind_call(self).to_s }\nend\n" + box.("memo :body"), "Box.body", "Box.body"],
  ["MO13 the top, on an instance class", "def has_note(name) = define_method(name) { :odd }\nclass Box\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["MO14 the top, on a class it takes", "def has_note(klass, name) = klass.define_method(name) { :odd }\n" + plain + "has_note(Box.singleton_class, :body)\n", "Box.body", "Box.body"],
  ["MO15 a refined-free module function", "module Notes\n  module_function\n  def add(klass, name) = klass.define_method(name) { :odd }\nend\n" + plain + "Notes.add(Box.singleton_class, :body)\n", "Box.body", "Box.body"],
  ["MO16 a base class's define_method on self", "class Base\n  def self.has_note(name) = singleton_class.define_method(name) { :odd }\nend\nclass Box < Base\n  def self.body = 1\n  has_note :body\nend\n", "Box.body", "Box.body"],
  ["MO17 a module's own self, extended", "module Notes\n  def has_note(name) = singleton_class.define_method(name) { :odd }\nend\nclass Box\n  extend Notes\n  def self.body = 1\n  has_note :body\nend\n", "Box.body", "Box.body"],
  ["MO18 Comparable", "module Comparable\n  def has_note(name) = define_method(name) { :odd }\nend\nclass Module\n  include Comparable\nend\n" + box.("has_note :body"), "Box.body", "Box.body"],
  ["MO19 the top, undef and super", "def drop(name) = remove_method(name)\nclass Base\n  def self.body = :odd\nend\nclass Box < Base\n  def self.body = 1\n  class << self\n    drop :body\n  end\nend\n", "Box.body", "Box.body"],
].freeze
