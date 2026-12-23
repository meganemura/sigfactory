# frozen_string_literal: true

# More ways the line of a class is not what the text seems to say, tried on
# the head that asks every text to agree on it, and a class whose own raise
# comes by a macro. A thread that has ended gives nil for raise. OWN is a
# raise with no argument, since a reader takes none.
#
#   bin/probe verification/raising_ends/line_cases.rb
#
# At acde7fc38 five are wrong on Steep and scarp: a constant that const_set
# makes from a composed name or that a sent name sets, and a constant or a
# class in a text that is run.
G = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
OWN = "def get(flag = false) = flag ? \"a\" : raise"
NEW = "Q.new {}.tap(&:join).get"
CASES = [
  ["control", "class Q\n  #{OWN}\nend\n", "Q.new.get(true)"],
  ["Struct member", "class Q < Struct.new(:raise)\n  #{OWN}\nend\n", "Q.new(1).get"],
  ["Struct member, a constant", "Q = Struct.new(:raise) do\n  #{OWN}\nend\n", "Q.new(1).get"],
  ["Struct member two up", "class Row < Struct.new(:id, :raise)\nend\nclass Q < Row\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["Data member", "class Q < Data.define(:raise)\n  #{OWN}\nend\n", "Q.new(raise: 1).get"],
  ["Struct member by a splat", "class Q < Struct.new(*%i[id raise])\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["Struct member by a text", "class Q < Struct.new(\"raise\".to_sym)\n  #{OWN}\nend\n", "Q.new(1).get"],
  ["attr_reader", "class Q\n  attr_reader :raise\n  def initialize = @raise = 1\n  #{OWN}\nend\n", "Q.new.get"],
  ["attr", "class Q\n  attr :raise\n  def initialize = @raise = 1\n  #{OWN}\nend\n", "Q.new.get"],
  ["attr_accessor of a parent", "class Row\n  attr_accessor :raise\nend\nclass Q < Row\n  #{OWN}\nend\n", "Q.new.get"],
  ["alias_method", "class Q\n  def say(*) = 1\n  alias_method :raise, :say\n  #{G}\nend\n", "Q.new.get"],
  ["alias", "class Q\n  def say(*) = 1\n  alias raise say\n  #{G}\nend\n", "Q.new.get"],
  ["define_method", "class Q\n  define_method(:raise) { |*| 1 }\n  #{G}\nend\n", "Q.new.get"],
  ["define_method of a list", "class Q\n  %i[raise fail].each { |name| define_method(name) { |*| 1 } }\n  #{G}\nend\n", "Q.new.get"],
  ["def_delegator", "require \"forwardable\"\nclass Q\n  extend Forwardable\n  def_delegator :rows, :size, :raise\n  def rows = [1]\n  #{OWN}\nend\n", "Q.new.get"],
  ["def_delegators", "require \"forwardable\"\nclass Row\n  def raise = 1\nend\nclass Q\n  extend Forwardable\n  def_delegators :row, :raise\n  def row = Row.new\n  #{OWN}\nend\n", "Q.new.get"],
  ["undef and method_missing", "class Q\n  undef_method :raise\n  def method_missing(name, *) = name == :raise ? 1 : super\n  def respond_to_missing?(*) = true\n  #{G}\nend\n", "Q.new.get"],
  ["undef keyword and method_missing", "class Q\n  undef raise\n  def method_missing(name, *) = 1\n  def respond_to_missing?(*) = true\n  #{G}\nend\n", "Q.new.get"],
  ["class_eval of a text", "class Q\n  class_eval \"def raise(*) = 1\"\n  #{G}\nend\n", "Q.new.get"],
  ["class_eval of another class", "class Q\n  #{G}\nend\nQ.class_eval { def raise(*) = 1 }\n", "Q.new.get"],
  ["reopened", "class Q\n  #{G}\nend\nclass Q\n  def raise(*) = 1\nend\n", "Q.new.get"],
  ["reopened by a path", "module Jobs\n  class Q\n    #{G}\n  end\nend\nclass Jobs::Q\n  def raise(*) = 1\nend\n", "Jobs::Q.new.get", "Jobs::Q#get"],
  ["private raise", "class Q\n  #{G}\n  private def raise(*) = 1\nend\n", "Q.new.get"],
  ["a mixin", "module Quiet\n  def raise(*) = 1\nend\nclass Q\n  include Quiet\n  #{G}\nend\n", "Q.new.get"],
  ["a mixin of a mixin", "module Quiet\n  def raise(*) = 1\nend\nmodule Loud\n  include Quiet\nend\nclass Q\n  include Loud\n  #{G}\nend\n", "Q.new.get"],
  ["a mixin of Object", "module Quiet\n  def raise(*) = 1\nend\nclass Object\n  include Quiet\nend\nclass Q\n  #{G}\nend\n", "Q.new.get"],
  ["a mixin by send", "module Quiet\n  def raise(*) = 1\nend\nclass Q\n  #{G}\nend\nQ.send(:include, Quiet)\n", "Q.new.get"],
  ["a mixin of an object", "module Quiet\n  def raise(*) = 1\nend\nclass Q\n  #{G}\nend\n", "Q.new.extend(Quiet).get"],
  ["a singleton def", "class Q\n  #{G}\nend\nROW = Q.new\ndef ROW.raise(*) = 1\n", "ROW.get"],
  ["a child", "class Q\n  #{G}\nend\nclass Leaf < Q\n  def raise(*) = 1\nend\n", "Leaf.new.get"],
  ["a child by Class.new", "class Q\n  #{G}\nend\nLeaf = Class.new(Q) { def raise(*) = 1 }\n", "Leaf.new.get"],
  ["a def of Object", "class Q\n  #{G}\nend\nclass Object\n  def raise(*) = 1\nend\n", "Q.new.get"],
  ["a def at the top", "class Q\n  #{G}\nend\ndef raise(*) = 1\n", "Q.new.get"],
  ["a def of Kernel", "class Q\n  #{G}\nend\nmodule Kernel\n  def raise(*) = 1\nend\n", "Q.new.get"],
  ["a refinement", "module Quiet\n  refine Object do\n    def raise(*) = 1\n  end\nend\nusing Quiet\nclass Q\n  #{G}\nend\n", "Q.new.get"],
  ["a refinement of the class", "module Quiet\n  refine Kernel do\n    def raise(*) = 1\n  end\nend\nusing Quiet\nclass Q\n  #{G}\nend\n", "Q.new.get"],
  ["a class made by a multiple write", "Worker, Other = Thread, 1\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a class made by or", "Worker ||= Thread\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a class made by a path", "module Jobs\nend\nJobs::Worker = Thread\nclass Q < Jobs::Worker\n  #{G}\nend\n", NEW],
  ["a class made from the top", "module Jobs\n  ::Worker = Thread\n  class Worker2\n  end\nend\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a class made by a for", "for Worker in [Thread] do end\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a class made by a splat", "*Kinds, Worker = 1, Thread\nclass Q < Worker\n  #{G}\nend\n", NEW],
  ["a class beside a module of the name", "class Worker\nend\nmodule Jobs\n  Worker = Class.new(Thread)\nend\nmodule Jobs\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a name composed", "class Worker\nend\nmodule Jobs\n  const_set(\"Wor\" + \"ker\", Thread)\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a name composed in a string", "class Worker\nend\nmodule Jobs\n  part = \"ker\"\n  const_set(:\"Wor\#{part}\", Thread)\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a name set by send", "class Worker\nend\nmodule Jobs\n  send(\"const_\" \"set\", :Worker, Thread)\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["const_missing", "class Worker\nend\nmodule Jobs\n  def self.const_missing(name) = Thread\n  class Q < self::Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class from a text", "class Worker\nend\nmodule Jobs\n  module_eval \"Worker = Thread\"\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class of a text", "class Worker\nend\nmodule Jobs\n  module_eval \"class Worker < Thread; end\"\n  class Q < Worker\n    #{G}\n  end\nend\n", "Jobs::#{NEW}", "Jobs::Q#get"],
  ["a class of Ruby's own names", "class Queue2 < Thread\nend\nclass Q < Queue2\n  #{G}\nend\n", NEW],
  ["Mutex in a class of Thread", "class Thread\n  class Q < Thread\n    #{G}\n  end\nend\n", "Thread::#{NEW}", "Thread::Q#get"],
  ["a parent in another file", { "a.rb" => "class Worker < Thread\nend\n", "q.rb" => "require_relative \"a\"\nclass Q < Worker\n  #{G}\nend\n" }, NEW],
  ["Fiber", "class Q < Fiber\n  #{G}\nend\n", "f = Q.new { Fiber.yield; 1 }; f.resume; f.get"],
  ["Enumerator::Yielder", "class Q < Enumerator\n  #{G}\nend\n", "Q.new { 1 }.get(true)"]
].freeze
