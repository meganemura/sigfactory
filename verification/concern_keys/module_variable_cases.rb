# frozen_string_literal: true

# A variable that a module writes and reads, beside what the classes that hold the module write in
# it (Placed.agreed and the paths of an open module). In plain projects, in the form of bin/probe.
SIGNED = "module Signed\n  def sign = @mark = \"x\"\n  def mark = @mark\nend\n"
HOLD = "class Parcel\n  include Signed\nend\n"
CASES = [
  ["right, one host", "#{SIGNED}#{HOLD}", "Parcel.new.tap(&:sign).mark", "Signed#mark"],
  ["a host writes another class", "#{SIGNED}class Parcel\n  include Signed\n  def stamp = @mark = 1\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["a host writes what no text types", "#{SIGNED}require \"json\"\nclass Parcel\n  include Signed\n  def stamp(text) = @mark = JSON.parse(text)\nend\n", "Parcel.new.tap { _1.stamp(\"[1]\") }.mark", "Signed#mark"],
  ["a class below a host writes it", "#{SIGNED}#{HOLD}class Box < Parcel\n  def stamp = @mark = 1\nend\n", "Box.new.tap(&:stamp).mark", "Signed#mark"],
  ["a class above a host writes it", "#{SIGNED}class Base\n  def stamp = @mark = 1\nend\nclass Parcel < Base\n  include Signed\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["another module of the host writes it", "#{SIGNED}module Stamped\n  def stamp = @mark = 1\nend\nclass Parcel\n  include Signed\n  include Stamped\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["a module of a class below a host", "#{SIGNED}#{HOLD}module Stamped\n  def stamp = @mark = 1\nend\nclass Box < Parcel\n  include Stamped\nend\n", "Box.new.tap(&:stamp).mark", "Signed#mark"],
  ["a module of a class above a host", "#{SIGNED}module Stamped\n  def stamp = @mark = 1\nend\nclass Base\n  include Stamped\nend\nclass Parcel < Base\n  include Signed\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["a module held by a module", "#{SIGNED}module Wide\n  include Signed\n  def stamp = @mark = 1\nend\nclass Parcel\n  include Wide\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["a module that the module holds", "module Stamped\n  def stamp = @mark = 1\nend\nmodule Signed\n  include Stamped\n  def sign = @mark = \"x\"\n  def mark = @mark\nend\n#{HOLD}", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["an extend and an include", "#{SIGNED}class Parcel\n  include Signed\n  extend Signed\n  def self.stamp = @mark = 1\nend\n", "Parcel.tap(&:stamp).mark", "Signed#mark"],
  ["a class that extends itself alone", "#{SIGNED}#{HOLD}class Box\n  extend Signed\n  @mark = 1\nend\n", "Box.mark", "Signed#mark"],
  ["a class that extends itself, below", "#{SIGNED}#{HOLD}class Box\n  extend Signed\nend\nclass Low < Box\n  @mark = 1\nend\n", "Low.mark", "Signed#mark"],
  ["class << self includes it", "#{SIGNED}#{HOLD}class Box\n  class << self\n    include Signed\n    def stamp = @mark = 1\n  end\nend\n", "Box.tap(&:stamp).mark", "Signed#mark"],
  ["prepended", "#{SIGNED}class Parcel\n  prepend Signed\n  def stamp = @mark = 1\nend\n", "Parcel.new.tap(&:stamp).mark", "Signed#mark"],
  ["nil before a write", "#{SIGNED}#{HOLD}", "Parcel.new.mark", "Signed#mark"],
  ["a Struct holds it", "#{SIGNED}Parcel = Struct.new(:one) do\n  include Signed\n  def stamp = @mark = 1\nend\n", "Parcel.new(1).tap(&:stamp).mark", "Signed#mark"],
  ["a class made by a call holds it", "#{SIGNED}#{HOLD}class Desk\n  def make = Class.new { include Signed; def stamp = @mark = 1 }.new\nend\n", "Desk.new.make.tap(&:stamp).mark", "Signed#mark"],
  ["an object is extended", "#{SIGNED}#{HOLD}class Crate\n  def stamp = @mark = 1\n  def odd = extend(Signed)\nend\n", "Crate.new.tap(&:stamp).odd.mark", "Signed#mark"],
  ["an object is extended by a wider module", "#{SIGNED}#{HOLD}module Wide\n  include Signed\nend\nclass Crate\n  def stamp = @mark = 1\n  def odd = extend(Wide)\nend\n", "Crate.new.tap(&:stamp).odd.mark", "Signed#mark"],
  ["an object is extended by a found module", "#{SIGNED}#{HOLD}class Crate\n  def stamp = @mark = 1\n  def odd = extend(Parcel.included_modules.first)\nend\n", "Crate.new.tap(&:stamp).odd.mark", "Signed#mark"],
  ["an object is extended by the module itself", "module Signed\n  def self.lend(one) = one.extend(self)\n  def sign = @mark = \"x\"\n  def mark = @mark\nend\n#{HOLD}class Crate\n  def stamp = @mark = 1\nend\n", "Signed.lend(Crate.new.tap(&:stamp)).mark", "Signed#mark"],
  ["an object extended by a gem's call", "#{SIGNED}#{HOLD}require \"delegate\"\nclass Crate\n  def stamp = @mark = 1\nend\nclass Desk\n  def odd(one) = [Signed].inject(one) { |all, mod| all.extend(mod) }\nend\n", "Desk.new.odd(Crate.new.tap(&:stamp)).mark", "Signed#mark"],
  ["the module's method taken off the host", "#{SIGNED}#{HOLD}class Crate\n  def stamp = @mark = 1\n  def odd = Parcel.instance_method(:mark).bind_call(self)\nend\n", "Crate.new.tap(&:stamp).odd", "Signed#mark"],
  ["the module's method given to another class", "#{SIGNED}#{HOLD}class Crate\n  def stamp = @mark = 1\n  define_method(:mark, Parcel.instance_method(:mark))\nend\n", "Crate.new.tap(&:stamp).mark", "Signed#mark"],
  ["import_methods", "#{SIGNED}#{HOLD}module Fine\n  refine Array do\n    import_methods Signed\n  end\nend\nusing Fine\nclass Crate\n  def odd = [].tap { _1.instance_variable_set(:@mark, 1) }.mark\nend\n", "Crate.new.odd", "Signed#mark"],
  ["a host's own reader writes it", "#{SIGNED}class Parcel\n  include Signed\n  attr_accessor :mark\nend\n", "Parcel.new.tap { _1.mark = 1 }.then { Signed.instance_method(:mark).bind_call(_1) }", "Signed#mark"],
  ["a host writes the same class and nil", "#{SIGNED}class Parcel\n  include Signed\n  def clear = @mark = nil\nend\n", "Parcel.new.tap(&:clear).mark", "Signed#mark"],
  ["a host with a type of two classes", "#{SIGNED}class Parcel\n  include Signed\n  def stamp(any) = @mark = any ? 1 : \"b\"\nend\n", "Parcel.new.tap { _1.stamp(true) }.mark", "Signed#mark"],
  ["Object holds it", "#{SIGNED}class Object\n  include Signed\nend\nclass Crate\n  def stamp = @mark = 1\nend\n", "Crate.new.tap(&:stamp).mark", "Signed#mark"]
].each_slice(10).to_a.then { |parts| ENV["PART"] ? parts.fetch(ENV["PART"].to_i, []) : parts.flatten(1) }.freeze
