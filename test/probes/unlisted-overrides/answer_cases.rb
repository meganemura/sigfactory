# frozen_string_literal: true

# A module calls a method on self that every object has (`to_s`), and the
# object answers with a body that no def of its class shows. In the last forms
# a method of every object writes a variable, from a module that Ruby itself
# mixes into Object.
FMT = "module Fmt\n  def label = to_s\nend\nclass Card\n  def to_s = 7\nend\n"
LABEL = {
  "control" => ["class Kit\n  include Fmt\nend\n", "Kit.new.label"],
  "control, a struct with other members" => ["class Kit < Struct.new(:size)\n  include Fmt\nend\n", "Kit.new(1).label"],
  "below a struct" => ["class Kit < Struct.new(:to_s)\n  include Fmt\nend\n", "Kit.new(7).label"],
  "below a struct with a block" => ["class Kit < Struct.new(:to_s) { def a = 1 }\n  include Fmt\nend\n", "Kit.new(7).label"],
  "two below a struct" => ["class Base < Struct.new(:to_s)\nend\nclass Kit < Base\n  include Fmt\nend\n", "Kit.new(7).label"],
  "below a data" => ["class Kit < Data.define(:to_s)\n  include Fmt\nend\n", "Kit.new(to_s: 7).label"],
  "below a delegator" => ["require \"delegate\"\nclass Kit < SimpleDelegator\n  include Fmt\nend\n", "Kit.new(Card.new).label"],
  "two below a delegator" => ["require \"delegate\"\nclass Base < ::SimpleDelegator\nend\nclass Kit < Base\n  include Fmt\nend\n", "Kit.new(Card.new).label"],
  "below Delegator itself" => ["require \"delegate\"\nclass Kit < Delegator\n  include Fmt\n  def __getobj__ = @it\n  def __setobj__(it)\n    @it = it\n  end\nend\n", "Kit.new(Card.new).label"],
  "imported by a refinement" => ["module Ref\n  refine(Card) { import_methods Fmt }\nend\nusing Ref\nSHOWN = Card.new.label\n", "SHOWN"],
  "imported from a list" => ["module Ref\n  refine(Card) { [Fmt].each { |m| import_methods(m) } }\nend\nusing Ref\nSHOWN = Card.new.label\n", "SHOWN"],
  "a module function" => ["module Fmt\n  def self.to_s = 7\n  module_function :label\nend\n", "Fmt.label"],
  "a module function for all" => ["module Fmt\n  def self.to_s = 7\n  module_function\n  def label = to_s\nend\n", "Fmt.label"]
}.map { |name, (code, value)| [name, "#{FMT}#{code}", value, "Fmt#label"] }
Q = "class Q\n  def initialize = @a = 1\n  def get = @a\nend\n"
WRITE = "q = Q.new; q.send(:shift, 'x'); q.get"
CASES = (LABEL + [

  ["a module of pp writes", "#{Q}require \"pp\"\nmodule PP::ObjectMixin\n  def shift(v) = @a = v\nend\n", WRITE, "Q#get"],
  ["a module of pp writes, nested", "#{Q}require \"pp\"\nclass PP\n  module ObjectMixin\n    def shift(v) = @a = v\n  end\nend\n", WRITE, "Q#get"],
  ["an accessor in a module of pp", "#{Q}require \"pp\"\nmodule PP::ObjectMixin\n  attr_writer :a\n  def shift(v) = self.a = v\nend\n", WRITE, "Q#get"]
]).freeze
