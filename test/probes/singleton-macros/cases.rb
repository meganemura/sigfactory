# A macro that defines an instance method, called where self is a class's singleton class: it replaces
# the class method, though the macro's text names no singleton.
# [name, source, expression, target]
use = "class Box\n  def self.body = 1\n  class << self\n    extend Notes\n    has_note :body\n  end\nend\n"
CASES = [
  ["a string", "module Notes\n  def has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      def \#{name} = :odd\n    CODE\n  end\nend\n" + use, "Box.body", "Box.body"],
  ["define_method", "module Notes\n  def has_note(name) = define_method(name) { :odd }\nend\n" + use, "Box.body", "Box.body"],
  ["define_method of a literal", "module Notes\n  def has_note(_name) = define_method(:body) { :odd }\nend\n" + use, "Box.body", "Box.body"],
  ["a class_eval block", "module Notes\n  def has_note(_name)\n    class_eval do\n      def body = :odd\n    end\n  end\nend\n" + use, "Box.body", "Box.body"],
  ["attr_reader", "module Notes\n  def has_note(name) = attr_reader(name)\nend\n" + use, "Box.body", "Box.body"],
  ["alias_method", "module Notes\n  def has_note(name) = alias_method(name, :to_s)\nend\n" + use, "Box.body", "Box.body"],
  ["class_eval on the singleton class", "Hook = ->(klass) { klass.class_eval { def body = :odd } }\nclass Box\n  def self.body = 1\nend\nHook.call(Box.singleton_class)\n", "Box.body", "Box.body"],
  ["a method that takes the class", "module Notes\n  def self.has_note(klass) = klass.define_method(:body) { :odd }\nend\nclass Box\n  def self.body = 1\nend\nNotes.has_note(Box.singleton_class)\n", "Box.body", "Box.body"],
  ["a base class's macro", "class Module\n  def has_note(name) = define_method(name) { :odd }\nend\nclass Box\n  def self.body = 1\n  class << self\n    has_note :body\n  end\nend\n", "Box.body", "Box.body"],
  ["prepend in a method", "module Over\n  def body = :odd\nend\nmodule Notes\n  def has_note(_name) = prepend(Over)\nend\n" + use, "Box.body", "Box.body"],
].freeze
