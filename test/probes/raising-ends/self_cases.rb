# frozen_string_literal: true

# Whose raise it is. Thread#raise and Fiber#raise return on a thread that has
# ended and on another fiber, so an exit that raises gives no value only
# where self is surely no such object. The class around the def settles it; a
# module, Object, or Kernel does not, since any object may hold their
# methods. And a name that a text hands to a call may become a method.
# [name, source, run-time expression, target]
RAISING = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
FAILING = "def get(flag = false) = flag ? \"a\" : fail(\"x\")"
ENDED = "Thread.new {}.tap(&:join)"
CASES = [
  ["RS1 a class of its own", "class Q\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS2 a child of Thread", "class Q < Thread\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS3 a module in a Thread", "module Q\n  #{RAISING}\nend\nclass T < Thread\n  include Q\nend\n", "T.new {}.tap(&:join).get", "Q#get"],
  ["RS4 a module in a Fiber", "module Q\n  #{RAISING}\nend\nclass T < Fiber\n  include Q\nend\n", "f = T.new { begin; Fiber.yield; rescue => e; 5; end }; f.resume; f.get", "Q#get"],
  ["RS5 a module extended on a Thread", "module Q\n  #{RAISING}\nend\nclass T\n  def self.made = #{ENDED}.extend(Q)\nend\n", "T.made.get", "Q#get"],
  ["RS6 a module prepended to Thread", "module Q\n  #{RAISING}\nend\nThread.prepend(Q)\n", "#{ENDED}.get", "Q#get"],
  ["RS7 a module in another in a Thread", "module Q\n  #{RAISING}\nend\nmodule R\n  include Q\nend\nclass T < Thread\n  include R\nend\n", "T.new {}.tap(&:join).get", "Q#get"],
  ["RS8 Object opened, a Thread", "class Object\n  #{RAISING}\nend\n", "#{ENDED}.get", "Object#get"],
  ["RS9 Kernel opened, a Thread", "module Kernel\n  #{RAISING}\nend\n", "#{ENDED}.get", "Kernel#get"],
  ["RS10 DelegateClass of Thread", "require \"delegate\"\nclass Q < DelegateClass(Thread)\n  #{RAISING}\nend\n", "Q.new(#{ENDED}).get", "Q#get"],
  ["RS11 a module in a delegator", "require \"delegate\"\nmodule Q\n  #{RAISING}\nend\nclass T < SimpleDelegator\n  include Q\nend\n", "T.new(#{ENDED}).get", "Q#get"],
  ["RS12 an OpenStruct child, a key", "require \"ostruct\"\nclass Q < OpenStruct\n  def get(flag = false) = flag ? \"a\" : raise\nend\n", "Q.new(raise: 5).get", "Q#get"],
  ["RS13 an OpenStruct child, a key at run time", "require \"ostruct\"\nclass Q < OpenStruct\n  def get(flag = false) = flag ? \"a\" : fail\nend\n", "Q.new(\"fa\" \"il\" => 5).get", "Q#get"],
  ["RS14 a name that a macro takes", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  given :raise\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS15 a name in a list", "class Q\n  %w[raise other].each { |name| define_method(name) { |*| 5 } }\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS16 a name of fail leaves raise alone", "class Q\n  STATES = %w[pass fail].freeze\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS17 a name of fail holds fail", "class Q\n  STATES = %w[pass fail].freeze\n  #{FAILING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS18 a module's own method", "module Q\n  def self.get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n", "Q.get(true)", "Q.get"],
  ["RS19 class << self", "class Q\n  class << self\n    #{RAISING}\n  end\nend\n", "Q.get(true)", "Q.get"],
  ["RS20 a class made in a def", "class Q\n  def get = made.new {}.tap(&:join).got\n  def made\n    Class.new(Thread) do\n      def got(flag = false) = flag ? \"a\" : raise(\"x\")\n    end\n  end\nend\n", "Q.new.get", "Q#get"],
  ["RS21 a constant assigned a Thread, opened", "Q = Thread\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS22 a constant assigned a child of Thread, opened", "Q = Class.new(Thread)\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS23 a class made with two superclasses", "if ENV[\"NO\"]\n  class Q\n  end\nelse\n  class Q < Thread\n  end\nend\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS24 a nested constant ahead of a class", "class Worker\nend\nmodule Jobs\n  Worker = Thread\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS25 an inherited class ahead of a class", "class Base\n  class Worker < Thread\n  end\nend\nclass Worker\nend\nclass Leaf < Base\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Leaf::Q.new {}.tap(&:join).get", "Leaf::Q#get"],
  ["RS26 a class set by name, opened", "Object.const_set(:Q, Thread)\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS27 a class set by a name in a list", "%w[Q].each { |name| Object.const_set(name, Thread) }\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS28 a grandchild of a constant", "Worker = Class.new(Thread)\nclass Worker\nend\nclass Q < Worker\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS29 a signature's class ahead of a class", "class Backtrace\nend\nclass Location\nend\nclass Leaf < Thread\n  class Backtrace < Location\n    #{RAISING}\n  end\nend\n", "Leaf::Backtrace.new.get(true)", "Leaf::Backtrace#get"],
  ["RS30 a name that a writer takes", "class Q\n  class << self\n    def made=(name)\n      define_method(name) { |*| 5 }\n    end\n  end\n  #{RAISING}\nend\nQ.made = :raise\n", "Q.new.get", "Q#get"],
  ["RS31 a name that a writer gives back", "class Q\n  define_method(Struct.new(:x).new.x = :raise) { |*| 5 }\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS32 a child of a class of its own", "class Base\nend\nclass Q < Base\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS33 opened again with no superclass", "class Base\nend\nclass Q < Base\nend\nclass Q\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS34 a child of an error", "class Q < StandardError\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["RS35 a record's child", "class Q < Struct.new(:id)\n  #{RAISING}\nend\n", "Q.new(1).get(true)", "Q#get"],
  ["RS36 a name with an escape", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  given :\"ra\\x69se\"\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS37 a name in two parts", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  given \"ra\" \"ise\"\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS38 a name that a list ends", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  %w[ra pra].each { |start| given \"\#{start}ise\" }\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS39 a class set by a computed name", "Object.const_set([\"Q\"].join, Thread)\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS40 a class set by code in a string", "eval \"Q = Thread\"\nclass Q\n  #{RAISING}\nend\n", "Q.new {}.tap(&:join).get", "Q#get"],
  ["RS41 a nested class set by a joined name", "class Worker\nend\nmodule Jobs\n  const_set(\"Wor\" + \"ker\", Thread)\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS42 a nested class set by a sent call", "class Worker\nend\nmodule Jobs\n  send(\"const_\" \"set\", :Worker, Thread)\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS43 a nested class written in a string", "class Worker\nend\nmodule Jobs\n  module_eval \"class Worker < Thread; end\"\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS44 a nested class written in code no literal gives", "class Worker\nend\nmodule Jobs\n  code = [\"Worker\", \"Thread\"].join(\" = \")\n  module_eval code\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS45 a name in code that runs", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  class_eval \"given :raise\"\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS46 a name in code held first", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  code = \"given :raise\"\n  class_eval code\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS47 a name in code in code", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  class_eval \"class_eval 'given :raise'\"\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS48 a name with an escape in code", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  class_eval 'given :\"ra\\x69se\"'\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS49 a name put together", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  given(\"ra\" + \"ise\")\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS50 a name added to", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  name = \"ra\"\n  name += \"ise\"\n  given name\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS51 a def in code held first", "class Q\n  def self.given(name) = define_method(name) { |*| 5 }\n  code = \"def raise(*) = 5\"\n  class_eval code\n  #{RAISING}\nend\n", "Q.new.get", "Q#get"],
  ["RS52 a nested class set by a call in code", "class Worker\nend\nmodule Jobs\n  module_eval \"const_set(:Worker, Thread)\"\n  class Q < Worker\n    #{RAISING}\n  end\nend\n", "Jobs::Q.new {}.tap(&:join).get", "Jobs::Q#get"],
  ["RS53 a message that says raise", "class Q\n  HELP = \"To raise an issue: write to us, or fail\"\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
].freeze
