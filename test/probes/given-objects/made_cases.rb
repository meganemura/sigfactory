# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A class below one that a call makes, or below a delegator, answers names that no def of it shows, and a
# refinement or a module function runs a module's method where the module is no ancestor by a class statement.
FMT = "module Fmt\n  def label = to_s\nend\nmodule Plain\n  def label2 = to_s\nend\nclass Two\n  include Plain\nend\n"
CARD = "class Card\n  def to_s = 7\nend\n"
CASES = [
  ["struct", "#{FMT}class Kit < Struct.new(:to_s)\n  include Fmt\nend\n", "Kit.new(7).label", "Fmt#label"],
  ["data", "#{FMT}class Kit < Data.define(:to_s)\n  include Fmt\nend\n", "Kit.new(to_s: 7).label", "Fmt#label"],
  ["below a struct", "#{FMT}class Kit < Struct.new(:to_s)\nend\nclass Low < Kit\n  include Fmt\nend\n", "Low.new(7).label", "Fmt#label"],
  ["below a named struct", "#{FMT}Kit = Struct.new(:to_s)\nclass Low < Kit\n  include Fmt\nend\n", "Low.new(7).label", "Fmt#label"],
  ["below a named struct, by a module", "#{FMT}module Out\n  include Fmt\nend\nKit = Struct.new(:to_s)\nclass Low < Kit\n  include Out\nend\n", "Low.new(7).label", "Fmt#label"],
  ["included from outside", "#{FMT}class Kit < Struct.new(:to_s)\nend\nKit.include(Fmt)\n", "Kit.new(7).label", "Fmt#label"],
  ["delegator", "#{FMT}#{CARD}require \"delegate\"\nclass Kit < SimpleDelegator\n  include Fmt\nend\n", "Kit.new(Card.new).label", "Fmt#label"],
  ["delegator class", "#{FMT}#{CARD}require \"delegate\"\nclass Kit < DelegateClass(Card)\n  include Fmt\nend\n", "Kit.new(Card.new).label", "Fmt#label"],
  ["struct, own def", "class Kit < Struct.new(:to_s)\n  def label = to_s\nend\n", "Kit.new(7).label", "Kit#label"],
  ["refinement", "#{FMT}#{CARD}module Ref\n  refine(Card) { import_methods Fmt }\nend\nusing Ref\nSHOWN = Card.new.label\n", "SHOWN", "Fmt#label"],
  ["module function", "#{FMT}module Fmt\n  def self.to_s = 7\n  module_function :label\nend\n", "Fmt.label", "Fmt#label"],
  ["bare module function", "module Fmt\n  module_function\n  def label = to_s\n  def self.to_s = 7\nend\n", "Fmt.label", "Fmt#label"],
  ["module function from outside", "#{FMT}Fmt.send(:module_function, :label)\ndef Fmt.to_s = 7\n", "Fmt.label", "Fmt#label"],
  ["the other module (right)", "#{FMT}#{CARD}class Kit < Struct.new(:to_s)\n  include Fmt\nend\n", "Two.new.label2.class.to_s", "Plain#label2"],
  ["a struct with other members (right)", "#{FMT}class Kit < Struct.new(:size)\n  include Fmt\nend\n", "Kit.new(1).label", "Fmt#label"],
  ["a module of pp", "class Box\n  attr_reader :size\n  def initialize = @size = 1\nend\nrequire \"pp\"\nmodule PP::ObjectMixin\n  def swap(value) = @size = value\nend\n", "(box = Box.new; box.swap(\"x\"); box.size)", "Box#size"]
].freeze
