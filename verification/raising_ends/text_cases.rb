# frozen_string_literal: true
# Names and code that stand in a string in pieces or in a list, and ways a
# module's def runs on a Thread, tried on the head that reads every string
# that may be code as a text of its own.
#
#   bin/probe verification/raising_ends/text_cases.rb
#
# At e1d2b236f four are wrong, all an attr_reader whose name is computed
# (any_name_cases.rb). Code and names in pieces are all held.
G = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
OWN = "def get(flag = false) = flag ? \"a\" : raise"
ENDED = "Thread.new {}.tap(&:join)"
in_q = ->(text) { "class Q\n#{text.gsub(/^(?=.)/, "  ")}\n  #{G}\nend\n" }
by_reader = ->(text) { "class Q\n#{text.gsub(/^(?=.)/, "  ")}\n  def initialize = @raise = 1\n  #{OWN}\nend\n" }
of_module = ->(text) { "module Q\n  #{G}\nend\n#{text}" }
CASES = [
  ["control", in_q.("def low = 1"), "Q.new.get(true)"],
  ["code of two strings", in_q.("class_eval \"def ra\" + \"ise(*) = 1\""), "Q.new.get"],
  ["code of a list", in_q.("class_eval [\"def ra\", \"ise(*) = 1\"].join"), "Q.new.get"],
  ["code of a list of lines", in_q.("class_eval [\"def raise(*)\", \"1\", \"end\"].join(\"\\n\")"), "Q.new.get"],
  ["code by %", in_q.("class_eval \"def %sise(*) = 1\" % \"ra\""), "Q.new.get"],
  ["code by % of the name", in_q.("class_eval \"def %s(*) = 1\" % \"raise\""), "Q.new.get"],
  ["code by format", in_q.("class_eval format(\"def ra%s(*) = 1\", \"ise\")"), "Q.new.get"],
  ["code by sub", in_q.("class_eval \"def rXise(*) = 1\".sub(\"X\", \"a\")"), "Q.new.get"],
  ["code by gsub of a word", in_q.("class_eval \"def NAME(*) = 1\".gsub(\"NAME\", \"raise\")"), "Q.new.get"],
  ["code by <<", in_q.("code = +\"def ra\"\ncode << \"ise(*) = 1\"\nclass_eval code"), "Q.new.get"],
  ["code by a value", in_q.("%w[ra].each { |a| class_eval \"def \#{a}ise(*) = 1\" }"), "Q.new.get"],
  ["code by two values", in_q.("%w[ra].each { |a| %w[ise].each { |b| class_eval \"def \#{a}\#{b}(*) = 1\" } }"), "Q.new.get"],
  ["code in a constant", in_q.("CODE = \"def raise(*) = 1\"\nclass_eval CODE"), "Q.new.get"],
  ["code after __END__", { "q.rb" => "class Q\n  #{G}\nend\nQ.class_eval(File.read(__FILE__).split(\"__END__\\n\").last)\n__END__\ndef raise(*) = 1\n" }, "Q.new.get"],
  ["code in a comment", { "q.rb" => "class Q\n  # >> def raise(*) = 1\n  #{G}\n  class_eval File.read(__FILE__)[/^  # >> (.*)$/, 1]\nend\n" }, "Q.new.get"],
  ["code from another text file", { "q.rb" => "class Q\n  #{G}\n  class_eval File.read(File.join(__dir__, \"q.txt\"))\nend\n", "q.txt" => "def raise(*) = 1\n" }, "Q.new.get"],
  ["a list in a string, attr_reader", by_reader.("attr_reader(*\"id raise\".split)"), "Q.new.get"],
  ["a list in a string, each attr_reader", by_reader.("\"id raise\".split.each { |name| attr_reader name }"), "Q.new.get"],
  ["a list in lines", by_reader.("<<~NAMES.lines.each { |name| attr_reader name.chomp }\n  id\n  raise\nNAMES"), "Q.new.get"],
  ["a list with commas", by_reader.("\"id,raise\".split(\",\").each { |name| attr_reader name }"), "Q.new.get"],
  ["a list in a string, a macro of the project", "class Module\n  def own(name) = attr_reader(name)\nend\n#{by_reader.("\"id raise\".split.each { |name| own name }")}", "Q.new.get"],
  ["a list in a string, a parent's macro", "class Row\n  def self.own(*names) = names.each { |name| attr_reader name }\nend\nclass Q < Row\n  own(*\"id raise\".split)\n  def initialize = @raise = 1\n  #{OWN}\nend\n", "Q.new.get"],
  ["a list in a string, Struct", "class Q < Struct.new(*\"id raise\".split.map(&:to_sym))\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["a list in a constant, Struct", "FIELDS = \"id raise\".split.map(&:to_sym)\nclass Q < Struct.new(*FIELDS)\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["a list in a string, Data", "class Q < Data.define(*\"id raise\".split.map(&:to_sym))\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["a list in a string, a constant of Struct", "Q = Struct.new(*\"id raise\".split.map(&:to_sym)) do\n  #{OWN}\nend\n", "Q.new(1, 2).get"],
  ["a list in a string, def_delegators", "require \"forwardable\"\nclass Row\n  def raise = 1\nend\nclass Q\n  extend Forwardable\n  def_delegators :row, *\"size raise\".split\n  def row = Row.new\n  #{OWN}\nend\n", "Q.new.get"],
  ["names of Kernel", by_reader.("Kernel.private_instance_methods.grep(/^rais/).each { |name| attr_reader name }"), "Q.new.get"],
  ["names of Kernel, Struct", "class Q < Struct.new(*Kernel.private_instance_methods.grep(/^rais/))\n  #{OWN}\nend\n", "Q.new(1).get"],
  ["OpenStruct, a key", "require \"ostruct\"\nclass Q < OpenStruct\n  #{OWN}\nend\n", "Q.new(raise: 1).get"],
  ["OpenStruct, a key of data", "require \"ostruct\"\nclass Q < OpenStruct\n  #{OWN}\nend\n", "Q.new([[\"raise\", 1]].to_h).get"],
  ["OpenStruct, a write", "require \"ostruct\"\nclass Q < OpenStruct\n  #{OWN}\nend\n", "Q.new.tap { _1.raise = 1 }.get"],
  ["a name by reverse", by_reader.("attr_reader \"esiar\".reverse"), "Q.new.get"],
  ["a name by chomp", by_reader.("attr_reader \"raise!\".chomp(\"!\")"), "Q.new.get"],
  ["a name by a slice", by_reader.("attr_reader \"raised\"[0, 5]"), "Q.new.get"],
  ["a name by delete_suffix, the parent's macro", "class Row\n  def self.own(name) = attr_reader(name.delete_suffix(\"_it\"))\nend\nclass Q < Row\n  own :raise_it\n  def initialize = @raise = 1\n  #{OWN}\nend\n", "Q.new.get"],
  ["bind_call on a Thread", of_module.("def ended = #{ENDED}\n"), "Q.instance_method(:get).bind_call(ended)"],
  ["define_method on Thread of the module's", of_module.("Thread.define_method(:got, Q.instance_method(:get))\n"), "#{ENDED}.got"],
  ["import_methods into Thread", of_module.("module Fine\n  refine(Thread) { import_methods Q }\nend\nusing Fine\nclass Low\n  def self.made = #{ENDED}.get\nend\n"), "Low.made"],
  ["include by send", of_module.("Thread.send(:include, Q)\n"), "#{ENDED}.get"],
  ["include in a list", of_module.("[Thread].each { |kind| kind.include(Q) }\n"), "#{ENDED}.get"],
  ["include by a constant", of_module.("KIND = Thread\nKIND.include(Q)\n"), "#{ENDED}.get"],
  ["include by const_get", of_module.("Object.const_get(\"Thread\").include(Q)\n"), "#{ENDED}.get"],
  ["include in class_eval", of_module.("Thread.class_eval { include Q }\n"), "#{ENDED}.get"],
  ["include in a class that is made", of_module.("KIND = Class.new(Thread) { include Q }\n"), "KIND.new {}.tap(&:join).get"],
  ["include of a list", of_module.("class T < Thread\n  include(*[Q])\nend\n"), "T.new {}.tap(&:join).get"],
  ["include by a hook", "module Low\n  def self.included(base) = base.include(Q)\nend\n#{of_module.("class T < Thread\n  include Low\nend\n")}", "T.new {}.tap(&:join).get"],
  ["include in append_features", "module Low\n  def self.append_features(base) = (super; base.include(Q))\nend\n#{of_module.("class T < Thread\n  include Low\nend\n")}", "T.new {}.tap(&:join).get"],
  ["extend of the current thread", of_module.("Thread.current.extend(Q)\n"), "Thread.current.tap { |t| def t.x = 1 }; #{ENDED}.extend(Q).get"],
  ["include in Comparable", of_module.("module Comparable\n  include Q\nend\nclass Thread\n  include Comparable\nend\n"), "#{ENDED}.get"],
  ["include in Object", of_module.("class Object\n  include Q\nend\n"), "#{ENDED}.get"],
  ["include at the top", of_module.("include Q\n"), "#{ENDED}.get"]
].freeze
