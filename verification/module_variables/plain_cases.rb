# frozen_string_literal: true

# A module's variable, where a class that no text shows as its host runs the module's method, or
# Ruby runs the expression of each case.
SEAL = "module Signed\n  def seal = tap { @seal = 1 }\n  def sealed = @seal || 0\nend\nclass Parcel\n  include Signed\nend\n"
WAX = "class Wax\n  def melt = tap { @seal = \"s\" }\nend\n"
DROP = "class Drop < Wax\nend\n"
desk = ->(body) { "#{SEAL}#{WAX}#{DROP}class Desk\n  def go(one)\n    #{body.gsub("\n", "\n    ")}\n  end\nend\n" }
gone = "Desk.new.go(Drop.new.melt)"
CASES = [
  ["right", "#{SEAL}#{WAX}", "Parcel.new.seal.sealed", "Signed#sealed"],
  ["bind_call", desk.("Signed.instance_method(:sealed).bind_call(one)"), gone, "Signed#sealed"],
  ["bind", desk.("Signed.instance_method(:sealed).bind(one).call"), gone, "Signed#sealed"],
  ["public_instance_method", desk.("Signed.public_instance_method(:sealed).bind_call(one)"), gone, "Signed#sealed"],
  ["define_method of a method object", desk.("Drop.define_method(:own, Signed.instance_method(:sealed))\none.own"), gone, "Signed#sealed"],
  ["define_method in the class", "#{SEAL}#{WAX}class Drop < Wax\n  define_method(:own, Signed.instance_method(:sealed))\nend\n", "Drop.new.melt.own", "Signed#sealed"],
  ["append_features", desk.("Signed.send(:append_features, Drop)\none.sealed"), gone, "Signed#sealed"],
  ["extend_object", desk.("Signed.send(:extend_object, one)\none.sealed"), gone, "Signed#sealed"],
  ["include by a send", desk.("Drop.send(:include, Signed)\none.sealed"), gone, "Signed#sealed"],
  ["include of a list", desk.("Drop.include(*[Signed])\none.sealed"), gone, "Signed#sealed"],
  ["include of what a block is given", desk.("Signed.then { |part| Drop.include(part) }\none.sealed"), gone, "Signed#sealed"],
  ["singleton_class", desk.("one.singleton_class.include(Signed)\none.sealed"), gone, "Signed#sealed"],
  ["class << one", desk.("class << one\n  include Signed\nend\none.sealed"), gone, "Signed#sealed"],
  ["extend by a method object", desk.("[Signed].each(&one.method(:extend))\none.sealed"), gone, "Signed#sealed"],
  ["a refinement that imports it", "#{SEAL}#{WAX}#{DROP}module Waxed\n  refine Drop do\n    import_methods Signed\n  end\nend\nusing Waxed\nclass Desk\n  def go(one) = one.sealed\nend\n", gone, "Signed#sealed"],
  ["a macro that includes what it is given", "#{SEAL}class Wax\n  def self.takes(part) = include(part)\n  def melt = tap { @seal = \"s\" }\nend\nclass Drop < Wax\n  takes Signed\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a hook of the class above", "#{SEAL}class Wax\n  def self.inherited(kind)\n    super\n    kind.include(Signed)\n  end\n  def melt = tap { @seal = \"s\" }\nend\n#{DROP}", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a hook of another module", "#{SEAL}module Stamped\n  def self.included(kind) = kind.include(Signed)\nend\nclass Wax\n  include Stamped\n  def melt = tap { @seal = \"s\" }\nend\n", "Wax.new.melt.sealed", "Signed#sealed"],
  ["a Struct with the module", "#{SEAL}Drop = Struct.new(:part) do\n  include Signed\n  def melt = tap { @seal = \"s\" }\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a Class.new with the module", "#{SEAL}#{WAX}Drop = Class.new(Wax) { include Signed }\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a class_eval of a text", "#{SEAL}#{WAX}#{DROP}Drop.class_eval(\"include Signed\")\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a module made with it", "#{SEAL}#{WAX}Made = Module.new { include Signed }\nclass Drop < Wax\n  include Made\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a prepend", "#{SEAL}#{WAX}class Drop < Wax\n  prepend Signed\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a module that is a member of a constant", "#{SEAL}#{WAX}PARTS = { \"a\" => Signed }.freeze\nclass Drop < Wax\n  include PARTS.fetch(\"a\")\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a block run on the host", "#{SEAL}class Wax\n  def self.melt(one) = one.instance_eval { @seal = \"s\" }\nend\n", "one = Parcel.new; Wax.melt(one); one.sealed", "Signed#sealed"],
  ["a block of the writer kept and run on the host", "#{SEAL}class Wax\n  def melter = proc { @seal = \"s\" }\nend\nclass Desk\n  def go(one) = one.instance_exec(&Wax.new.melter)\nend\n", "one = Parcel.new; Desk.new.go(one); one.sealed", "Signed#sealed"],
  ["a writer's method on the host", "#{SEAL}module Melts\n  def melt = tap { @seal = \"s\" }\nend\nclass Wax\n  include Melts\nend\nclass Desk\n  def go(one) = Melts.instance_method(:melt).bind_call(one)\nend\n", "Desk.new.go(Parcel.new).sealed", "Signed#sealed"],
  ["a writer's method defined on the host", "#{SEAL}module Melts\n  def melt = tap { @seal = \"s\" }\nend\nclass Wax\n  include Melts\nend\nParcel.define_method(:melt, Melts.instance_method(:melt))\n", "Parcel.new.melt.sealed", "Signed#sealed"],
  ["a class made of the host with dup", "#{SEAL}#{WAX}Twin = Parcel.dup\nclass Twin\n  def melt = tap { @seal = \"s\" }\nend\n", "Twin.new.melt.sealed", "Signed#sealed"],
  ["a class with a superclass by a call", "#{SEAL}class Pick\n  def self.base = Parcel\nend\nclass Drop < Pick.base\n  def melt = tap { @seal = \"s\" }\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a class with a superclass by another name", "#{SEAL}Box = Parcel\nclass Drop < Box\n  def melt = tap { @seal = \"s\" }\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["a module function", "module Signed\n  module_function\n  def seal = (@seal = 1; self)\n  def sealed = @seal || 0\nend\nclass Parcel\n  include Signed\nend\nmodule Signed\n  class << self\n    def melt = tap { @seal = \"s\" }\n  end\nend\n", "Signed.melt; Signed.sealed", "Signed.sealed"],
  ["a host copied into", "#{SEAL}#{WAX}class Desk\n  def go(one, two) = one.instance_variables.each { |name| two.instance_variable_set(name, one.instance_variable_get(name)) } && two\nend\n", "Desk.new.go(Wax.new.melt, Parcel.new).sealed", "Signed#sealed"]
].freeze
