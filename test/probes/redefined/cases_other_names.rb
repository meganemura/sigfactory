# frozen_string_literal: true
BOX = "class C\n  def x = 1\nend\n"
INNER = "class Base\n  class Inner\n    def x = 1\n  end\nend\nclass Sub < Base\nend\n"

# Two names of one class: Ruby finds a constant through Object, and through what
# the class around it inherits or mixes in.
CASES = [
  ["O1 define_method", "#{BOX}::Object::C.define_method(:x) { 's' }\n", "C.new.x", "C#x"],
  ["O2 Object::", "#{BOX}Object::C.define_method(:x) { 's' }\n", "C.new.x", "C#x"],
  ["O3 class_eval", "#{BOX}Object::C.class_eval { def x = 's' }\n", "C.new.x", "C#x"],
  ["O4 class body", "#{BOX}class Object::C\n  def x = 's'\nend\n", "C.new.x", "C#x"],
  ["O5 alias_method", "#{BOX}Object::C.alias_method(:x, :to_s)\n", "C.new.x", "C#x"],
  ["O6 class_eval string", "#{BOX}::Object::C.class_eval(\"def x = 's'\")\n", "C.new.x", "C#x"],
  ["O7 prepend", "#{BOX}module M\n  def x = 's'\nend\n::Object::C.prepend(M)\n", "C.new.x", "C#x"],
  ["O8 singleton", "class C\n  def self.x = 1\nend\nObject::C.define_singleton_method(:x) { 's' }\n", "C.x", "C.x"],
  ["O9 def Object::C.x", "class C\n  def self.x = 1\nend\ndef (Object::C).x = 's'\n", "C.x", "C.x"],
  ["I1 inherited path", "#{INNER}Sub::Inner.define_method(:x) { 's' }\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I2 inherited class_eval", "#{INNER}Sub::Inner.class_eval { def x = 's' }\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I3 inherited lexical", "#{INNER}class Sub\n  Inner.define_method(:x) { 's' }\nend\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I4 inherited lexical eval", "#{INNER}class Sub\n  Inner.class_eval { def x = 's' }\nend\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I5 module mixed in", "module Has\n  class Inner\n    def x = 1\n  end\nend\nclass Sub\n  include Has\nend\nSub::Inner.define_method(:x) { 's' }\n", "Has::Inner.new.x", "Has::Inner#x"],
  ["I6 self path", "class Base\n  class Inner\n    def x = 1\n  end\n  self::Inner.define_method(:x) { 's' }\nend\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I7 inherited, prepend", "#{INNER}module M\n  def x = 's'\nend\nSub::Inner.prepend(M)\n", "Base::Inner.new.x", "Base::Inner#x"],
  ["I8 inherited, singleton", "class Base\n  class Inner\n    def self.x = 1\n  end\nend\nclass Sub < Base\nend\nSub::Inner.define_singleton_method(:x) { 's' }\n", "Base::Inner.x", "Base::Inner.x"],
  ["I9 def on it", "class Base\n  class Inner\n    def self.x = 1\n  end\nend\nclass Sub < Base\nend\nclass Sub\n  def Inner.x = 's'\nend\n", "Base::Inner.x", "Base::Inner.x"]
].freeze
