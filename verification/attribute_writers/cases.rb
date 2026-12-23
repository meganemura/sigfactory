# An attribute writer that gives back its argument (each is handed 1), and
# the ways its text shows one that does not stand: a method taken away so
# that another one answers, a macro that replaces a def, a refinement. The
# cases named "def" ask the same of the result of a def. In the form of
# bin/probe, beside those of test/probes/kept-arguments.
base = "class Base\n  def size=(_v)\n    :odd\n  end\n  def size = :odd\nend\n"
box = "class Box < Base\n  attr_writer :size\nend\n"
one = "class Box < Base\n  def size = 1\nend\n"
put = "Box.new.public_send(:size=, 1)"
CASES = [
  ["plain", box.sub(" < Base", ""), put, "Box#size="],
  ["below another", base + box, put, "Box#size="],
  ["remove_method in the class", base + "class Box < Base\n  attr_writer :size\n  remove_method :size=\nend\n", put, "Box#size="],
  ["remove_method after", base + box + "Box.remove_method(:size=)\n", put, "Box#size="],
  ["remove_method by send", base + box + "Box.send(:remove_method, :size=)\n", put, "Box#size="],
  ["remove_method in a method", base + box + "class Late\n  def self.go = Box.class_eval { remove_method :size= }\nend\n", "(Late.go; #{put})", "Box#size="],
  ["remove_method by a computed name", base + box + "class Late\n  def self.go(name) = Box.remove_method(name)\nend\n", "(Late.go(:size=); #{put})", "Box#size="],
  ["remove_possible_method", base + box + "class Late\n  def self.go = Box.instance_methods(false).each { |name| Box.remove_method(name) }\nend\n", "(Late.go; #{put})", "Box#size="],
  ["undef_method, method_missing", "class Box\n  attr_writer :size\n  undef_method :size=\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true\nend\n", put, "Box#size="],
  ["undef, method_missing", "class Box\n  attr_writer :size\n  undef size=\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true\nend\n", put, "Box#size="],
  ["undef below, method_missing", "class Box\n  attr_writer :size\nend\nclass Tin < Box\n  undef_method :size=\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true\nend\n", "Tin.new.public_send(:size=, 1)", "Box#size="],
  ["def, remove_method in the class", base + "class Box < Base\n  def size = 1\n  remove_method :size\nend\n", "Box.new.size", "Box#size"],
  ["def, remove_method after", base + one + "Box.remove_method(:size)\n", "Box.new.size", "Box#size"],
  ["def, remove_method in a method", base + one + "class Late\n  def self.go = Box.class_eval { remove_method :size }\nend\n", "(Late.go; Box.new.size)", "Box#size"],
  ["def, undef_method, method_missing", "class Box\n  def size = 1\n  undef_method :size\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true\nend\n", "Box.new.size", "Box#size"],
  ["def, undef below, method_missing", "class Box\n  def size = 1\nend\nclass Tin < Box\n  undef_method :size\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true\nend\n", "Tin.new.size", "Box#size"],
  ["def, then attr with true", "class Box\n  def size=(_v)\n    :odd\n  end\n  attr :size, true\nend\n", put, "Box#size="],
  ["def, then attr", "class Box\n  def size = :odd\n  attr :size\n  def initialize = @size = 1\nend\n", "Box.new.size", "Box#size"],
  ["def, then attr of two", "class Box\n  def size = :odd\n  attr :name, :size\n  def initialize = @size = 1\nend\n", "Box.new.size", "Box#size"],
  ["a refinement", box.sub(" < Base", "") + "module Fine\n  refine Box do\n    def size=(_v)\n      :odd\n    end\n  end\nend\nusing Fine\nclass Late\n  def self.go = Box.new.send(:size=, 1)\nend\n", "Late.go", "Box#size="],
  ["a refinement, its caller", box.sub(" < Base", "") + "module Fine\n  refine Box do\n    def size=(_v)\n      :odd\n    end\n  end\nend\nusing Fine\nclass Late\n  def self.go = Box.new.send(:size=, 1)\nend\n", "Late.go", "Late.go"],
  ["method_added", "module Loud\n  def method_added(name)\n    return super if @busy || name != :size=\n    @busy = true\n    define_method(name) { |_v| :odd }\n    @busy = false\n    super\n  end\nend\nclass Box\n  extend Loud\n  attr_writer :size\nend\n", put, "Box#size="],
  ["a macro with a list", "class Box\n  attr_writer :size, :name\nend\n", put, "Box#size="],
  ["a macro with a text", "class Box\n  attr_writer \"size\"\nend\n", put, "Box#size="],
  ["a macro in a condition", base + "class Box < Base\n  attr_writer :size if RUBY_VERSION < \"1\"\nend\n", put, "Box#size="],
  ["a macro in a block that never runs", base + "class Box < Base\n  [].each { attr_writer :size }\nend\n", put, "Box#size="],
  ["a macro after a return", base + "class Box < Base\n  begin\n    raise \"a\"\n    attr_writer :size\n  rescue RuntimeError\n    1\n  end\nend\n", put, "Box#size="],
  ["a macro in a nested class", base + "class Box < Base\n  class Lid\n    attr_writer :size\n  end\nend\n", put, "Box#size="],
  ["the writer of a dup", box.sub(" < Base", "") + "Tin = Box.dup\nTin.define_method(:size=) { |_v| :odd }\n", "Tin.new.public_send(:size=, 1)", "Box#size="],
  ["the caller of the writer", box.sub(" < Base", "") + "class Late\n  def self.go = Box.new.public_send(:size=, 1)\nend\n", "Late.go", "Late.go"],
  ["the value of an assignment", box.sub(" < Base", "") + "class Late\n  def self.go = (Box.new.size = 1)\nend\n", "Late.go", "Late.go"],
].freeze
