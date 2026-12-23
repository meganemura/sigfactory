# A module of the project's own that some code puts on an object of Ruby's:
# the method that the checker reads there gives another value. Each way hands
# the module on from another place, beside a module that extends itself, which
# hands nothing on.
box = "class Box\n  def go = [1, 2].count\nend\n"
quiet = "module Quiet\n  extend self\n  def hush = 1\nend\n"
loud = "module Loud\n  def count(*) = \"s\"\nend\n"
row = ->(name, code, expr = "Box.new.go") { [name, "#{box}#{quiet}#{code}\n", expr, "Box#go"] }
CASES = [
  row.("the module of another module", "#{loud}module Outer\n  include Loud\nend\nArray.prepend(Outer)"),
  row.("a module of a list", "#{loud}[Loud].each { |each| Array.prepend(each) }"),
  row.("a module in a hash", "#{loud}{ mod: Loud }.each_value { Array.prepend(_1) }"),
  row.("a module by a method", "#{loud}def pick = Loud\nArray.prepend(pick)"),
  row.("a module by a parameter", "#{loud}module Put\n  def self.on(mod) = Array.prepend(mod)\nend\nPut.on(Loud)"),
  row.("a module by its own body", "module Loud\n  def count(*) = \"s\"\n  Array.prepend(self)\nend"),
  row.("a module by its own singleton method", "module Loud\n  def count(*) = \"s\"\n  def self.put = Array.prepend(self)\nend\nLoud.put"),
  row.("a module by its feature", "#{loud}Loud.send(:prepend_features, Array)"),
  row.("a module by another name", "#{loud}Other = Loud\nArray.prepend(Other)"),
  row.("a module with no name in a module", "module Shop\n  Array.prepend(Module.new { def count(*) = \"s\" })\nend"),
  row.("a module with no name in a local", "module Shop\n  odd = Module.new { def count(*) = \"s\" }\n  Array.prepend(odd)\nend"),
  row.("a module with no name in a constant", "module Shop\n  ODD = Module.new { def count(*) = \"s\" }\nend\nArray.prepend(Shop::ODD)"),
  row.("a module that a method makes", "class Make\n  def self.[](name) = Module.new { define_method(name) { |*| \"s\" } }\nend\nArray.prepend(Make[:count])"),
  row.("a module that a made one includes", "#{loud}Array.prepend(Module.new { include Loud })"),
  row.("a class of Ruby's own by another name", "#{loud}Rows = Array\nclass Rows\n  prepend Loud\nend"),
  row.("a class of Ruby's own reopened in a module", "#{loud}module Shop\n  class ::Array\n    prepend Loud\n  end\nend"),
  row.("the class of an object", "#{loud}[].class.prepend(Loud)"),
  row.("a refinement that imports", "module Loud\n  def count(*) = \"s\"\nend\nmodule Fine\n  refine Array do\n    import_methods Loud\n  end\nend\nusing Fine\nclass Box\n  def go = [1, 2].count\nend"),
  row.("a string that runs", "#{loud}Array.class_eval \"prepend Loud\""),
  row.("a class made below, by a block", "#{loud}Array.class_eval { prepend Loud }"),
  row.("a def at the top", "def count(*) = \"s\""),
  row.("a def at the top of a name every object answers", "class Box\n  def go = [1, 2].then { 1 }.frozen?\nend\nclass Object\n  def frozen? = \"s\"\nend"),
  row.("a module that the top includes, of a name of Kernel's", "module Loud\n  def format(*) = 1\nend\ninclude Loud\nclass Box\n  def go = format(\"%d\", 1)\nend"),
  row.("control: a module that the project's own class includes", "#{loud}class Till\n  include Loud\nend"),
  row.("control: a module put on the project's own class", "#{loud}class Till\nend\nTill.prepend(Loud)"),
  row.("control: a module that extends itself", "module Loud\n  extend self\n  def count(*) = \"s\"\nend"),
  row.("control: a module that the top includes", "#{loud}include Loud")
].freeze
