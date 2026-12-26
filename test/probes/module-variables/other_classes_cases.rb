# frozen_string_literal: true

# A module's variable, where a class that does not mix the module in writes
# one of the same name. The write says nothing of the module's, unless code
# may bring the two together.
SEAL = "module Signed\n  def seal = tap { @seal = 1 }\n  def sealed = @seal || 0\nend\nclass Parcel\n  include Signed\nend\n"
WAX = "class Wax\n  def melt = tap { @seal = \"s\" }\nend\n"
CASES = [
  ["MO a class apart (right)", "#{SEAL}#{WAX}", "Parcel.new.seal.sealed", "Signed#sealed"],
  ["MO a class below mixes it in", "#{SEAL}#{WAX}class Drop < Wax\n  include Signed\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["MO an object of the class", "#{SEAL}#{WAX}class Desk\n  def go(one) = one.extend(Signed)\nend\n", "Desk.new.go(Wax.new.melt).sealed", "Signed#sealed"],
  ["MO a class made at run time", "#{SEAL}#{WAX}class Desk\n  def go = Class.new(Wax) { include Signed }.new\nend\n", "Desk.new.go.melt.sealed", "Signed#sealed"],
  ["MO a copy of the module", "#{SEAL}#{WAX}Twin = Signed.dup\nclass Drop < Wax\n  include Twin\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["MO through another module", "#{SEAL}#{WAX}module Stamped\n  include Signed\nend\nclass Drop < Wax\n  include Stamped\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["MO a class above the host", "#{SEAL}#{WAX}class Drop < Wax\nend\nclass Drop\n  include Signed\nend\n", "Drop.new.melt.sealed", "Signed#sealed"],
  ["MO a class that extends it, and a write of Module", "module Signed\n  def seal = tap { @seal = 1 }\n  def sealed = @seal || 0\nend\nclass Parcel\n  extend Signed\nend\nclass Module\n  def melt = tap { @seal = \"s\" }\nend\n", "Parcel.melt.sealed", "Signed#sealed"],
  ["MO a class that extends it, and a write of its own", "module Signed\n  def seal = tap { @seal = 1 }\n  def sealed = @seal || 0\nend\nclass Parcel\n  extend Signed\n  def self.melt = tap { @seal = \"s\" }\nend\n", "Parcel.melt.sealed", "Signed#sealed"],
  ["MO every object", "#{SEAL}class Object\n  def melt = tap { @seal = \"s\" }\nend\n", "Parcel.new.melt.sealed", "Signed#sealed"],
  ["MO an attribute writer of the class", "#{SEAL}class Wax\n  attr_writer :seal\nend\nclass Drop < Wax\n  include Signed\nend\n", "Drop.new.tap { _1.seal = \"s\" }.sealed", "Signed#sealed"],
  ["MO by a computed mixin", "#{SEAL}#{WAX}Wax.include(Object.const_get(\"Sig\" + \"ned\"))\n", "Wax.new.melt.sealed", "Signed#sealed"]
].freeze
