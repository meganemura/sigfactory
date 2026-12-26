# frozen_string_literal: true

# A module that a class mixes in, which a text opens under a second name and
# which then writes a variable of the class. And a superclass or a module that
# const_missing gives.
BODY = "  def set\n    @x = 1\n    nil\n  end\n  def got = @x\nend\n"
READ = "q = Q.new; q.set; q.fill; q.got"
FILL = "  def fill\n    @x = 's'\n    nil\n  end\n"
mixed = lambda do |write, name = "Zk", word: "module"|
  ["module Zmix; end\nclass Q\n  include Zmix\n#{BODY}#{write}#{word} #{name}\n#{FILL}end\n", READ, "Q#got"]
end
CASES = [
  ["control: its own name", *mixed.("", "Zmix")],
  ["a constant", *mixed.("Zk = Zmix\n")],
  ["a constant in a module", *mixed.("module Zin\n  Zk = Zmix\nend\n", "Zin::Zk")],
  ["a constant by itself", *mixed.("Zk = Zmix.itself\n")],
  ["a constant of a multiple write", *mixed.("Zk, Zl = Zmix, 1\n")],
  ["a constant by const_set", *mixed.("Object.const_set(:Zk, Zmix)\n")],
  ["a module below", "class Zs\n  module Zmix; end\nend\nclass Q\n  include Zs::Zmix\n#{BODY}Zk = Zs::Zmix\nmodule Zk\n#{FILL}end\n", READ, "Q#got"],
  ["the scope under a second name", "class Zs\n  module Zmix; end\nend\nclass Q\n  include Zs::Zmix\n#{BODY}Zk = Zs\nmodule Zk::Zmix\n#{FILL}end\n", READ, "Q#got"],
  ["the scope opened under a second name", "class Zs\n  module Zmix; end\nend\nclass Q\n  include Zs::Zmix\n#{BODY}Zk = Zs\nclass Zk\n  module Zmix\n  #{FILL}  end\nend\n", READ, "Q#got"],
  ["the superclass", "class Zs; end\nclass Q < Zs\n#{BODY}Zk = Zs\nclass Zk\n#{FILL}end\n", READ, "Q#got"],
  ["the superclass below", "class Zo\n  class Zs; end\nend\nclass Q < Zo::Zs\n#{BODY}Zk = Zo::Zs\nclass Zk\n#{FILL}end\n", READ, "Q#got"],
  ["the class", "class Q\n#{BODY}Zk = Q\nclass Zk\n#{FILL}end\n", READ, "Q#got"],
  ["extended", "module Zmix; end\nclass Q\n  extend Zmix\n  class << self\n#{BODY}end\nZk = Zmix\nmodule Zk\n#{FILL}end\n", "Q.set; Q.fill; Q.got", "Q.got"],
  ["extended below", "class Zs\n  module Zmix; end\nend\nclass Q\n  extend Zs::Zmix\n  class << self\n#{BODY}end\nZk = Zs::Zmix\nmodule Zk\n#{FILL}end\n", "Q.set; Q.fill; Q.got", "Q.got"],
  ["const_missing, included by a short name", "module Zother\n#{FILL}end\nclass Zs\n  def self.const_missing(n) = Zother\nend\nclass Q < Zs\n  include Keeps\n#{BODY}", READ, "Q#got"],
  ["const_missing, by a scope", "module Zother\n#{FILL}end\nclass Zs\n  def self.const_missing(n) = Zother\nend\nclass Q\n  include Zs::Keeps\n#{BODY}", READ, "Q#got"],
  ["const_missing on Object", "module Zother\n#{FILL}end\nclass Object\n  def self.const_missing(n) = Zother\nend\nclass Q\n  include Keeps\n#{BODY}", READ, "Q#got"],
  ["const_missing, the superclass", "class Zother\n#{FILL}end\nclass Zs\n  def self.const_missing(n) = Zother\nend\nclass Q < Zs::Keeps\n#{BODY}", READ, "Q#got"],
  ["a module that no text defines, by autoload", "class Zs\n  autoload :Keeps, './none'\nend\nclass Q\n  include Comparable\n#{BODY.sub("= @x", "= (@x)")}", "q = Q.new; q.set; q.got", "Q#got"],
  ["control: a module of Ruby", "class Q\n  include Comparable\n#{BODY}", "q = Q.new; q.set; q.got", "Q#got"],
  ["const_missing by a string of code", "module Zother\n#{FILL}end\nObject.class_eval 'def self.const_missing(n) = Zother'\nclass Q\n  include Keeps\n#{BODY}", READ, "Q#got"],
  ["const_missing by define_singleton_method", "module Zother\n#{FILL}end\nclass Zs; end\nZs.define_singleton_method(:const_missing) { |_| Zother }\nclass Q\n  include Zs::Keeps\n#{BODY}", READ, "Q#got"],
  ["control: const_missing beside a module the text has", "module Zother; end\nmodule Keeps; end\nclass Zs\n  def self.const_missing(n) = Zother\nend\nclass Q < Zs\n  include Keeps\n  include Comparable\n#{BODY}", "q = Q.new; q.set; q.got", "Q#got"],
  ["control: a module that holds a constant", "module Zmix\n  LIMIT = 2\n  def other = @y = 'a'\nend\nclass Q\n  include Zmix\n#{BODY}", "q = Q.new; q.set; q.got", "Q#got"]
].freeze
