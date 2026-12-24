# frozen_string_literal: true

# A module's variable where only a text that runs later mixes the module in (rule G17 of the
# hand-off). Beside the forms of test/probes/module-variables: the class that gets the module is a
# library's or Ruby's and writes the variable itself, or the write is one that names no class. In the
# form of bin/probe; the module itself loses its variables, so Stamped, which includes it, is mixed in. PART (0, 1, 2) takes a third.
signed = ->(var = "@seal") { "module Signed\n  def seal = #{var} = 1\n  def sealed = #{var}\nend\nclass Parcel\n  include Signed\nend\nmodule Stamped\n  include Signed\nend\n" }
row = ->(name, text, value, var = "@seal", pre = "") { [name, "#{pre}#{signed.(var)}#{text}", value, "Signed#sealed"] }
into = ->(what) { "[#{what}].each { |one| one.include Stamped }\n" }
ALL = [
  row.("right, no mixin", "", "Parcel.new.tap(&:seal).sealed"),
  row.("right, a class of the app", "class Crate\nend\n#{into.("Crate")}", "Crate.new.tap(&:seal).sealed"),
  row.("a connection's address", into.("Net::HTTP"), "Net::HTTP.new(\"a\").sealed", "@address", "require \"net/http\"\n"),
  row.("a set's hash", into.("Set"), "Set.new.sealed", "@hash"),
  row.("a logger's name", into.("Logger"), "Logger.new(nil, progname: \"a\").sealed", "@progname", "require \"logger\"\n"),
  row.("a delegator", "class Wrap < SimpleDelegator\nend\n#{into.("Wrap")}", "Wrap.new(\"a\").sealed", "@delegate_sd_obj", "require \"delegate\"\n"),
  row.("an error's key", into.("OptionParser::ParseError"), "OptionParser::ParseError.new(\"a\").sealed", "@args", "require \"optparse\"\n"),
  row.("a class below a library's", "class Wire < Net::HTTP\nend\n#{into.("Wire")}", "Wire.new(\"a\").sealed", "@address", "require \"net/http\"\n"),
  row.("an object of a library's", "def mark(one) = one.extend(Stamped)\n", "send(:mark, Net::HTTP.new(\"a\")).sealed", "@address", "require \"net/http\"\n"),
  row.("an object of a library's, in a block", "def mark(all) = all.each { |one| one.extend(Stamped) }\n", "send(:mark, [Net::HTTP.new(\"a\")]).first.sealed", "@address", "require \"net/http\"\n"),
  row.("Marshal", "class Crate\nend\n#{into.("Crate")}def back(text) = Marshal.load(text)\n", "Crate.new.tap { |one| one.instance_variable_set(:@seal, \"s\") }.then { send(:back, Marshal.dump(_1)) }.sealed"),
  row.("a computed name", "class Crate\nend\n#{into.("Crate")}def put(one, name) = one.instance_variable_set(name, \"s\")\n", "c = Crate.new; send(:put, c, :@seal); c.sealed"),
  row.("a list of names", "class Crate\n  def initialize(all) = all.each { |k, v| instance_variable_set(\"@\#{k}\", v) }\nend\n#{into.("Crate")}", "Crate.new({ seal: \"s\" }).sealed"),
  row.("a struct's class", "Crate = Struct.new(:a) do\n  def relabel = @seal = \"s\"\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("Data's class", "Crate = Class.new do\n  def relabel = @seal = \"s\"\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a class in a def", "def crate\n  Class.new { def relabel = @seal = \"s\" }.include(Stamped)\nend\n", "send(:crate).new.tap(&:relabel).sealed"),
  row.("a write by an operator", "class Crate\n  def initialize = @seal = \"s\"\n  def relabel = @seal += \"t\"\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a write by an or", "class Crate\n  def relabel = @seal ||= \"s\"\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a write by a multiple assignment", "class Crate\n  def relabel = (@seal, @other = \"s\", 1)\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a write by a rescue", "class Crate\n  def relabel\n    raise \"x\"\n  rescue => @seal\n    1\n  end\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a write by for", "class Crate\n  def relabel\n    for @seal in [\"s\"] do; end\n  end\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("a write of a value with no type", "class Crate\n  def relabel(one) = @seal = one\nend\n#{into.("Crate")}", "Crate.new.tap { _1.relabel(\"s\") }.sealed"),
  row.("a write of nil", "class Crate\n  def relabel = @seal = nil\nend\n#{into.("Crate")}", "Crate.new.tap(&:relabel).sealed"),
  row.("remove_instance_variable", "class Crate\n  def relabel = remove_instance_variable(:@seal)\nend\n#{into.("Crate")}", "Crate.new.tap(&:seal).tap(&:relabel).sealed"),
  row.("a class with a module of its own that writes", "module Marked\n  def relabel = @seal = \"s\"\nend\nclass Crate\nend\ndef mark = Crate.include(Marked, Stamped)\n", "send(:mark); Crate.new.tap(&:relabel).sealed"),
  row.("prepend", "class Crate\n  def initialize = @seal = \"s\"\nend\ndef mark = Crate.prepend(Stamped)\n", "send(:mark); Crate.new.sealed"),
  row.("a module that includes, later", "module Marked\n  def relabel = @seal = \"s\"\nend\ndef mark = Marked.include(Stamped)\nclass Crate\nend\ndef mix = Crate.include(Marked)\n", "send(:mark); send(:mix); Crate.new.tap(&:relabel).sealed"),
  row.("included do", "module Marked\n  def self.included(one)\n    one.include(Stamped)\n    one.class_eval { def relabel = @seal = \"s\" }\n  end\nend\nclass Crate\n  include Marked\nend\n", "Crate.new.tap(&:relabel).sealed"),
  row.("a refinement", "class Crate\n  attr_accessor :seal_mark\n  alias_method :other, :seal_mark=\nend\n#{into.("Crate")}", "Crate.new.tap(&:seal).sealed"),
  row.("attr_writer by a list", "class Crate\n  %i[seal other].each { attr_writer _1 }\nend\n#{into.("Crate")}", "Crate.new.tap { _1.seal = \"s\" }.sealed"),
  row.("Object's own file-level def", "def relabel = @seal = \"s\"\nclass Crate\nend\n#{into.("Crate")}", "Crate.new.tap { _1.send(:relabel) }.sealed")
].freeze
CASES = (ENV["PART"] ? ALL.select.with_index { |_, at| at % 3 == ENV["PART"].to_i } : ALL).freeze
