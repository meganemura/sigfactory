# frozen_string_literal: true

# A fold runs attr_writer on a class that comes as an argument, and the method
# it makes writes the variable. bin/probe-mutate found the form from a case of
# unsaid-names.
writer = ->(tool) { "class Q\n  def initialize = @name = 1\n  def get\n    self.name = \"a\"\n    @name\n  end\nend\nmodule Tool\n  def self.on(klass) = #{tool}\nend\nTool.on(Q)\n" }

CASES = [
  ["control: a call", writer.("klass.attr_writer(:name)"), "Q.new.get"],
  ["control: no writer made", writer.("klass").sub("self.name = \"a\"", "nil"), "Q.new.get"],
  ["reduce", writer.("[klass, :name].reduce(:attr_writer)"), "Q.new.get"],
  ["inject", writer.("[klass, :name].inject(:attr_writer)"), "Q.new.get"],
  ["reduce from a first value", writer.("[:name].reduce(klass, :attr_writer)"), "Q.new.get"]
].freeze
