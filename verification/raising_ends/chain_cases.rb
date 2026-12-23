# frozen_string_literal: true

# Whose raise it is, asked of the class around the def: ways its line of
# superclasses, or the self of a block in it, is not what the text seems to
# say. ENDED is a thread that has ended, on which raise gives nil.
#
#   bin/probe verification/raising_ends/chain_cases.rb
#
# At 2e368c7dd five are wrong on Steep and scarp, by one cause: the line of
# superclasses is read from what the text writes. A constant of a nested
# module or of a superclass stands before the class of the same name at the
# top, a constant that is assigned a class is opened with no superclass
# written, and a class made in two places has two superclasses.
G = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
ENDED = "Thread.new {}.tap(&:join)"
NEW = "Q.new {}.tap(&:join).get"
RUN = "def run(&) = #{ENDED}.instance_exec(&)"
CASES = [
  ["control", "class Q\n  #{G}\nend\n", "Q.new.get(true)"],
  ["a constant that holds Thread", "Worker = Thread\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a constant that holds a new child", "Worker = Class.new(Thread)\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a constant two steps away", "Worker = Thread\nHelper = Worker\nclass Q < Helper\n  #{G}\nend\n", NEW],
  ["a constant in a module", "module Jobs\n  Worker = Thread\nend\nclass Q < Jobs::Worker\n  #{G}\nend\n", NEW],
  ["a constant that shadows a class", "class Worker\nend\nmodule Jobs\n  Worker = Thread\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class that shadows a class", "class Worker\nend\nmodule Jobs\n  class Worker < Thread\n  end\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class that a path does not reach", "class Worker < Thread\nend\nmodule Jobs\n  class Worker\n  end\nend\nclass Jobs::Q < Worker\n  #{G}\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class found through a superclass", "class Base\n  class Worker < Thread\n  end\nend\nclass Worker\nend\nclass Leaf < Base\n  class Q < Worker\n    #{G}\n  end\nend\n", "Leaf::#{NEW}", "Leaf::Q#get"],
  ["a class found through a mixin", "module Base\n  class Worker < Thread\n  end\nend\nclass Leaf\n  include Base\n  class Q < Worker\n    #{G}\n  end\nend\n", "Leaf::#{NEW}", "Leaf::Q#get"],
  ["const_set", "Object.const_set(:Worker, Thread)\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a superclass by a call", "def kind = Thread\nclass Q < kind\n  #{G}\nend\n", NEW],
  ["a superclass by a condition", "class Q < (ENV[\"NO\"] ? Object : Thread)\n  #{G}\nend\n", NEW],
  ["a superclass by const_get", "class Q < Object.const_get(:Thread)\n  #{G}\nend\n", NEW],
  ["a class that a constant opens", "Q = Class.new(Thread)\nclass Q\n  #{G}\nend\n", NEW],
  ["a class that a constant opens, Thread", "Q = Thread\nclass Q\n  #{G}\nend\n", NEW],
  ["a class made in a condition", "if ENV[\"NO\"]\n  class Q\n  end\nelse\n  class Q < Thread\n  end\nend\nclass Q\n  #{G}\nend\n", NEW],
  ["a class removed and made again", "class Q\nend\nObject.send(:remove_const, :Q)\nclass Q < Thread\n  #{G}\nend\n", NEW],
  ["Class.new over it", "class Q\n  #{G}\nend\nT = Class.new(Q) { def self.make = new }\n", "T.make.get(true)"],
  ["a singleton on Thread", "class Q\n  class << Thread\n    def make = 1\n  end\n  #{G}\nend\n", "Q.new.get(true)"],
  ["def in class << Thread.current", "class Q\n  def hold = Thread.new {}.tap(&:join)\n  def get\n    row = hold\n    class << row\n      #{G}\n    end\n    row.get\n  end\nend\n", "Q.new.get"],
  ["a return in a block another object runs", "class Q\n  #{RUN}\n  def get(flag = false)\n    run { return(flag ? \"a\" : raise(\"x\")) }\n    \"b\"\n  end\nend\n", "Q.new.get"],
  ["next in such a block", "class Q\n  #{RUN}\n  def get(flag = false) = run { next(flag ? \"a\" : raise(\"x\")) }\nend\n", "Q.new.get"],
  ["break in such a block", "class Q\n  #{RUN}\n  def get(flag = false) = run { break(flag ? \"a\" : raise(\"x\")) }\nend\n", "Q.new.get"],
  ["the value of such a block", "class Q\n  #{RUN}\n  def get(flag = false) = run { flag ? \"a\" : raise(\"x\") }\nend\n", "Q.new.get"],
  ["a local of such a block", "class Q\n  #{RUN}\n  def get(flag = false)\n    kept = \"b\"\n    run { kept = flag ? \"a\" : raise(\"x\") }\n    kept\n  end\nend\n", "Q.new.get"],
  ["an ivar of a block", "class Q\n  #{RUN}\n  def get(flag = false)\n    list = [\"b\"]\n    run { list[0] = (flag ? \"a\" : raise(\"x\")) }\n    list.first\n  end\nend\n", "Q.new.get"],
  ["a lambda another object runs", "class Q\n  def get(flag = false)\n    work = -> { flag ? \"a\" : raise(\"x\") }\n    #{ENDED}.instance_exec(&work)\n  end\nend\n", "Q.new.get"],
  ["a return under rescue in a block", "class Q\n  #{RUN}\n  def get(flag = false)\n    run do\n      return flag ? \"a\" : raise(\"x\")\n    rescue StandardError\n      return \"c\"\n    end\n    \"b\"\n  end\nend\n", "Q.new.get"],
  ["a return in define_method on a thread", "class Q\n  def get(flag = false)\n    row = #{ENDED}\n    row.define_singleton_method(:go) { next(flag ? \"a\" : raise(\"x\")) }\n    row.go\n  end\nend\n", "Q.new.get"],
  ["an own def with a Thread child's", "class Q\n  def self.get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\nclass T < Thread\n  define_singleton_method(:go, &Q.method(:get))\nend\n", "T.go(true)", "Q.get"],
  ["an own def in a module extended by a thread", "module Q\n  def self.get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n", "Q.get(true)", "Q.get"],
  ["class << self of a module, include", "module Q\n  class << self\n    #{G}\n  end\nend\n", "Q.get(true)", "Q.get"],
  ["an anonymous module mixed in", "class Q\n  include(Module.new { def other = 1 })\n  #{G}\nend\n", "Q.new.get(true)"],
  ["Thread mixed in by its methods", "class Q\n  define_method(:other, Kernel.instance_method(:itself))\n  #{G}\nend\n", "Q.new.get(true)"],
  ["Delegator", "require \"delegate\"\nclass Q < SimpleDelegator\n  #{G}\nend\n", "Q.new(#{ENDED}).get"],
  ["Delegator by a constant", "require \"delegate\"\nWrap = SimpleDelegator\nclass Q < Wrap\n  #{G}\nend\n", "Q.new(#{ENDED}).get"],
  ["BasicObject", "class Q < BasicObject\n  #{G}\n  def method_missing(*) = 5\nend\n", "Q.new.get"],
  ["BasicObject by a constant", "Blank = BasicObject\nclass Q < Blank\n  #{G}\n  def method_missing(*) = 5\nend\n", "Q.new.get"],
  ["OpenStruct by a constant", "require \"ostruct\"\nRow = OpenStruct\nclass Q < Row\n  #{G}\nend\n", "Q.new(\"ra\" \"ise\" => 5).get"],
  ["a child of a child of OpenStruct", "require \"ostruct\"\nclass Row < OpenStruct\nend\nclass Q < Row\n  #{G}\nend\n", "Q.new(\"ra\" \"ise\" => 5).get"],
].freeze
