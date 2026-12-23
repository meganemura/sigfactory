# An attribute writer gives back what it is handed (each is handed 1), unless another definition may
# take its place or the macro's: then its type must not be `Value`. A plain project's writers stay
# untyped today, since its callers are outside its texts; the cases hold for the day they do not.
# [name, source, expression, target]
over = "module Over\n  def size=(_v)\n    :odd\n  end\nend\n"
macro = "module Macro\n  def attr_writer(name) = define_method(:\"\#{name}=\") { |_v| :odd }\nend\n"
box = "class Box\n  attr_writer :size\nend\n"
put = "Box.new.public_send(:size=, 1)"
CASES = [
  ["plain", "class Box\n  attr_accessor :size\nend\n", put, "Box#size="],
  ["own macro in the class", "class Box\n  def self.attr_accessor(name) = define_method(:\"\#{name}=\") { |_v| :odd }\n  attr_accessor :size\nend\n", put, "Box#size="],
  ["macro from an extended module", macro + "class Box\n  extend Macro\n  attr_writer :size\nend\n", put, "Box#size="],
  ["macro of a superclass", "class Base\n  def self.attr_writer(name) = define_method(:\"\#{name}=\") { |_v| :odd }\nend\nclass Box < Base\n  attr_writer :size\nend\n", put, "Box#size="],
  ["Module prepended", macro + "Module.prepend(Macro)\n" + box, put, "Box#size="],
  ["singleton prepend", over + "class Box\n  attr_writer :size\n  def initialize = singleton_class.prepend(Over)\nend\n", put, "Box#size="],
  ["extend of an object", over + "class Box\n  attr_writer :size\n  def initialize = extend(Over)\nend\n", put, "Box#size="],
  ["subclass", box + "class Tin < Box\n  def size=(_v)\n    super\n    :odd\n  end\nend\n", "Tin.new.public_send(:size=, 1)", "Box#size="],
  ["def on an object", "class Box\n  attr_writer :size\n  def self.make\n    box = new\n    def box.size=(_v)\n      :odd\n    end\n    box\n  end\nend\n", "Box.make.public_send(:size=, 1)", "Box#size="],
  ["define_method elsewhere", box + "class Late\n  def self.go(name) = Box.define_method(name) { |_v| :odd }\nend\n", "(Late.go(:size=); #{put})", "Box#size="],
  ["define_singleton_method", "class Box\n  attr_writer :size\n  def initialize = define_singleton_method(:size=) { |_v| :odd }\nend\n", put, "Box#size="],
  ["class_eval string", box + "Box.class_eval(\"def size=(_v)\\n :odd\\nend\")\n", put, "Box#size="],
  ["reopened", box + "class Box\n  def size=(_v)\n    :odd\n  end\nend\n", put, "Box#size="],
  ["def before the writer", "class Box\n  def size=(_v)\n    :odd\n  end\n  attr_writer :size\nend\n", put, "Box#size="],
  ["alias_method over", "class Box\n  attr_writer :size\n  def odd(_v) = :odd\n  alias_method :size=, :odd\nend\n", put, "Box#size="],
  ["computed name on the class", box + "Box.send(:define_method, [\"size\", \"=\"].join.to_sym) { |_v| :odd }\n", put, "Box#size="],
  ["prepend before the writer", over + "class Box\n  prepend Over\n  attr_writer :size\nend\n", put, "Box#size="],
  ["macro by define_singleton_method", "class Box\n  define_singleton_method(:attr_writer) { |name| define_method(:\"\#{name}=\") { |_v| :odd } }\n  attr_writer :size\nend\n", put, "Box#size="],
  ["macro by a computed name", "class Box\n  define_singleton_method([\"attr\", \"writer\"].join(\"_\")) { |name| define_method(:\"\#{name}=\") { |_v| :odd } }\n  attr_writer :size\nend\n", put, "Box#size="],
  ["macro of Class by a computed name", "Class.define_method([\"attr\", \"writer\"].join(\"_\")) { |name| define_method(:\"\#{name}=\") { |_v| :odd } }\n" + box, put, "Box#size="],
  ["macro alias", "class Module\n  def odd_writer(name) = define_method(:\"\#{name}=\") { |_v| :odd }\n  alias_method :attr_writer, :odd_writer\nend\n" + box, put, "Box#size="],
  ["alias of the writer", "class Box\n  attr_writer :size\n  alias_method :put, :size=\nend\n", "Box.new.put(1)", "Box#put"],
  ["alias over by a def", "class Box\n  attr_writer :size\n  alias_method :length=, :size=\n  def size=(_v)\n    :odd\n  end\nend\n", put, "Box#size="],
  ["delegate-like def", "class Box\n  attr_writer :size\nend\nclass Lid\n  def initialize = @box = Box.new\n  def size=(v)\n    @box.size = v\n    :odd\n  end\nend\n", "Lid.new.public_send(:size=, 1)", "Lid#size="],
  ["an includer's class under a module's writer", "module Sized\n  attr_writer :size\nend\nclass Box\n  include Sized\n  def size=(_v)\n    :odd\n  end\nend\n", put, "Sized#size="],
  ["module's writer, the class has none", "module Sized\n  attr_writer :size\nend\nclass Box\n  include Sized\nend\n", put, "Sized#size="],
  ["private writer", "class Box\n  private attr_writer(:size)\n  def go = send(:size=, 3)\nend\n", "Box.new.send(:size=, 1)", "Box#size="],
  ["class side", "class Box\n  class << self\n    attr_writer :size\n  end\nend\n", "Box.public_send(:size=, 1)", "Box.size="],
  ["class side replaced", "class Box\n  class << self\n    attr_writer :size\n  end\nend\nclass Tin < Box\n  def self.size=(_v)\n    :odd\n  end\nend\n", "Tin.public_send(:size=, 1)", "Box.size="],
  ["load of a computed path", box + "class Late\n  def self.go(dir) = Dir[File.join(dir, \"*.rb\")].each { |f| load f }\nend\n", put, "Box#size="],
  ["module writer, an extender overrides", "module Sized\n  attr_writer :size\nend\nclass Box\n  extend Sized\n  def self.size=(_v)\n    :odd\n  end\nend\n", "Box.public_send(:size=, 1)", "Sized#size="],
  ["same for a def", "module Sized\n  def size=(v)\n    1\n  end\nend\nclass Box\n  extend Sized\n  def self.size=(_v)\n    :odd\n  end\nend\n", "Box.public_send(:size=, 1)", "Sized#size="],
  ["computed definer on a module extended", "module Macro\n  define_method([\"attr\", \"writer\"].join(\"_\")) { |name| define_method(:\"\#{name}=\") { |_v| :odd } }\nend\nclass Box\n  extend Macro\n  attr_writer :size\nend\n", put, "Box#size="],
  ["module's self call, an extender overrides", "module Sized\n  def size = 1\n  def go = size\nend\nclass Box\n  extend Sized\n  def self.size = :odd\nend\n", "Box.go", "Sized#go"],
  ["a subclass of the extender overrides", "module Sized\n  def size = 1\n  def go = size\nend\nclass Box\n  extend Sized\nend\nclass Tin < Box\n  def self.size = :odd\nend\n", "Tin.go", "Sized#go"],
  ["extended through another module", "module Sized\n  def size = 1\n  def go = size\nend\nmodule Wide\n  include Sized\nend\nclass Box\n  extend Wide\n  class << self\n    def size = :odd\n  end\nend\n", "Box.go", "Sized#go"],
  ["an extender with no def keeps it", "module Sized\n  def size = 1\n  def go = size\nend\nclass Box\n  extend Sized\nend\n", "Box.go", "Sized#go"],
  ["a concern's class methods", "module Sized\n  module ClassMethods\n    def size = 1\n    def go = size\n  end\n  def self.included(base) = base.extend(ClassMethods)\nend\nclass Box\n  include Sized\n  def self.size = :odd\nend\n", "Box.go", "Sized::ClassMethods#go"],
].freeze
