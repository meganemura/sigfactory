# frozen_string_literal: true

# A fold by the name of a definer runs it on the first value of the list.
made = ->(tool) { "class Q\n  def initialize = @name = 1\n  def get\n    self.name = 'a'\n    @name\n  end\nend\nmodule Tool\n  def self.on(klass) = #{tool}\nend\nTool.on(Q)\n" }
CASES = [
  ["FD1 reduce", made.("[klass, :name].reduce(:attr_writer)"), "Q.new.get", "Q#get"],
  ["FD2 inject from a first value, a string", made.("[:name].inject(klass, 'attr_accessor')"), "Q.new.get", "Q#get"],
  ["FD3 a send of reduce", made.("[klass, :name].public_send(:reduce, :attr_writer)"), "Q.new.get", "Q#get"],
  ["FD4 by a name that a call gives", made.("[klass, :name].reduce([:attr_writer].first)"), "Q.new.get", "Q#get"],
  ["FD5 a fold of a send", made.("[klass, :attr_writer].reduce(:method).call(:name)"), "Q.new.get", "Q#get"],
  ["FD6 a splat", made.("[klass, :name].reduce(*[:attr_writer])"), "Q.new.get", "Q#get"],
  ["FD7 an alias", "class Q\n  def initialize = @name = 1\n  def name=(value)\n    nil\n  end\n  def put(value) = @name = value\n  def get\n    self.name = 'a'\n    @name\n  end\nend\n[Q, :name=, :put].then { |k, a, b| [[k, a]].each { |c, d| c.alias_method(d, b) } }\n", "Q.new.get", "Q#get"],
  ["FD8 right, a sum", "class Q\n  def get = [1, 2].reduce(:+)\nend\n", "Q.new.get", "Q#get"]
].freeze
