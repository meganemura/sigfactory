# A string that a macro runs with class_eval defines on the class whose body calls the macro.
# [name, source, expression, target]
mac = "class Base\n  def self.has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      def \#{name} = :odd\n    CODE\n  end\n"
con = "module Notes\n  def has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      def \#{name} = :odd\n    CODE\n  end\nend\n"
CASES = [
  ["the class itself", con + "class Box\n  extend Notes\n  def body = 1\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["another class keeps it", con + "class Box\n  extend Notes\n  has_note :body\nend\nclass Tin\n  extend Notes\n  def body = 1\nend\n", "Tin.new.body", "Tin#body"],
  ["a subclass makes it", mac + "  def body = 1\n  def go = body\nend\nclass Box < Base\n  has_note :body\nend\n", "Box.new.go", "Base#go"],
  ["a subclass makes it, the method", mac + "  def body = 1\n  def go = body\nend\nclass Box < Base\n  has_note :body\nend\n", "Box.new.body", "Base#body"],
  ["an includer makes it", con + "module Lid\n  def body = 1\n  def go = body\nend\nclass Box\n  extend Notes\n  include Lid\n  has_note :body\nend\n", "Box.new.go", "Lid#go"],
  ["a class below the class", con + "class Box\n  extend Notes\n  has_note :body\nend\nclass Tin < Box\n  def body = 1\nend\n", "Tin.new.body", "Tin#body"],
  ["a class below reads it", con + "class Box\n  extend Notes\n  has_note :body\nend\nclass Tin < Box\n  def go = body\nend\n", "Tin.new.go", "Tin#go"],
  ["a module makes it on itself", con + "module Lid\n  extend Notes\n  def body = 1\n  has_note :body\nend\nclass Box\n  include Lid\nend\n", "Box.new.body", "Lid#body"],
  ["the macro on self", con + "class Box\n  extend Notes\n  def body = 1\n  self.has_note(:body)\nend\n", "Box.new.body", "Box#body"],
  ["the macro in a condition", con + "class Box\n  extend Notes\n  def body = 1\n  has_note :body if true\nend\n", "Box.new.body", "Box#body"],
  ["the macro in a block", con + "class Box\n  extend Notes\n  def body = 1\nend\nclass Tin\n  Box.class_eval { has_note :body }\nend\n", "Box.new.body", "Box#body"],
  ["the macro in a class method", con + "class Box\n  extend Notes\n  def body = 1\n  def self.go = has_note(:body)\nend\nBox.go\n", "Box.new.body", "Box#body"],
  ["the macro on a class by name", con + "class Box\n  extend Notes\n  def body = 1\nend\nclass Tin\n  Box.has_note :body\nend\n", "Box.new.body", "Box#body"],
  ["the string opens another class", "module Notes\n  def has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      class ::Tin\n        def \#{name} = :odd\n      end\n    CODE\n  end\nend\nclass Tin\n  def body = 1\nend\nclass Box\n  extend Notes\n  has_note :body\nend\n", "Tin.new.body", "Tin#body"],
  ["the string defines on another class", "module Notes\n  def has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      Tin.define_method(:\#{name}) { :odd }\n    CODE\n  end\nend\nclass Tin\n  def body = 1\nend\nclass Box\n  extend Notes\n  has_note :body\nend\n", "Tin.new.body", "Tin#body"],
  ["the string defines on the class side", con.sub("def \#{name}", "def self.\#{name}") + "class Box\n  extend Notes\n  def self.body = 1\n  has_note :body\nend\n", "Box.body", "Box.body"],
  ["the string runs in a nested class", con + "module Out\n  class Box\n    extend Notes\n    def body = 1\n    has_note :body\n  end\nend\n", "Out::Box.new.body", "Out::Box#body"],
  ["the same name of a class outside", con + "class Box\n  def body = 1\nend\nmodule Out\n  class Box\n    extend Notes\n    has_note :body\n  end\nend\n", "Box.new.body", "Box#body"],
  ["a class with a path", con + "module Out\nend\nclass Out::Box\n  extend Notes\n  def body = 1\n  has_note :body\nend\n", "Out::Box.new.body", "Out::Box#body"],
  ["an alias of the class", con + "class Box\n  extend Notes\n  def body = 1\nend\nLid = Box\nclass Lid\n  has_note :body\nend\n", "Box.new.body", "Box#body"],
].freeze
