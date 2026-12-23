# A module that one class of the texts holds runs on other objects too: a class
# that code hands to `include` while it runs, a class object that extends itself
# with it, or any object of Ruby's own that holds a module the text reopens. What
# the one known holder answers is no answer of theirs.
# [name, source, run-time value, target]
CASES = [
  ["extend in a method", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Tin\nend\nclass Run\n  def go = Tin.new.extend(Shown).label\nend\n", "Run.new.go", "Run#go"],
  ["extend in a method, module", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Tin\nend\nclass Run\n  def go = Tin.new.extend(Shown)\nend\n", "Run.new.go.label", "Shown#label"],
  ["extend on a parameter", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Run\n  def go(x) = x.extend(Shown)\nend\n", "Run.new.go(+'a').label", "Shown#label"],
  ["include by send", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Tin\nend\nclass Run\n  def go(k) = k.include(Shown)\nend\n", "(Run.new.go(Tin); Tin.new.label)", "Shown#label"],
  ["include at the end", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Tin\nend\nTin.include(Shown)\n", "Tin.new.label", "Shown#label"],
  ["comparable, used on a number", "module Comparable\n  def label = self.class.name\nend\nclass Box\n  include Comparable\n  def self.name = :s\nend\nclass Run\n  def go = 3.label\nend\n", "Run.new.go", "Comparable#label"],
  ["enumerable, used on a list", "module Enumerable\n  def label = self.class.name\nend\nclass Box\n  include Enumerable\n  def self.name = :s\nend\nclass Run\n  def go = [].label\nend\n", "Run.new.go", "Enumerable#label"],
  ["kernel", "module Kernel\n  def label = self.class.name\nend\nclass Box\n  def self.name = :s\nend\nclass Run\n  def go = [].label\nend\n", "Run.new.go", "Kernel#label"],
  ["include by a value", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = 1\nend\nclass Tin\n  def title = :s\nend\nclass Run\n  def go(k) = k.include(Shown)\nend\n", "(Run.new.go(Tin); Tin.new.label)", "Shown#label"],
  ["control", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = 1\nend\nclass Tin\n  def title = :s\nend\n", "Box.new.label", "Shown#label"],
  ["extend a value", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = 1\nend\nclass Tin\n  def title = :s\nend\nclass Run\n  def go(k) = k.extend(Shown)\nend\n", "Run.new.go(Tin.new).label", "Shown#label"],
  ["comparable", "module Comparable\n  def label = title\nend\nclass Box\n  include Comparable\n  def title = 1\nend\nclass String\n  def title = :s\nend\n", "'a'.label", "Comparable#label"],
  ["comparable, a library's method", "module Comparable\n  def label = size\nend\nclass Box\n  include Comparable\n  def size = 1\nend\n", "'a'.label.to_s + 'x'", "Comparable#label"],
  ["comparable, a library's method, kind", "module Comparable\n  def label = first\nend\nclass Box\n  include Comparable\n  def first = 1\nend\nclass Tin < Struct.new(:first)\n  include Comparable\nend\n", "Tin.new(:s).label", "Comparable#label"],
  ["comparable, bytes", "module Comparable\n  def label = numerator\nend\nclass Box\n  include Comparable\n  def numerator = :s\nend\n", "3.label", "Comparable#label"],
  ["enumerable", "module Enumerable\n  def label = first_one\n  def second = size\nend\nclass Box\n  include Enumerable\n  def size = :s\nend\n", "[1].second", "Enumerable#second"],
  ["include by a value, self class", "module Shown\n  def label = self.class.name\nend\nclass Box\n  include Shown\n  def self.name = :s\nend\nclass Tin\nend\nclass Run\n  def go(k) = k.include(Shown)\nend\n", "(Run.new.go(Tin); Tin.new.label)", "Shown#label"],
  ["include by a value, new", "module Shown\n  def label = self.class.make\nend\nclass Box\n  include Shown\n  def self.make = :s\nend\nclass Tin\n  def self.make = 1\nend\nclass Run\n  def go(k) = k.include(Shown)\nend\n", "(Run.new.go(Tin); Tin.new.label)", "Shown#label"],
  ["extends itself, included", "module Shown\n  extend self\n  def label = title\n  def title = 1\nend\nclass Box\n  include Shown\n  def title = :s\nend\n", "Shown.label", "Shown#label"],
  ["module_function", "module Shown\n  def title = 1\n  def label = title\n  module_function :title, :label\nend\nclass Box\n  include Shown\n  def title = :s\nend\n", "Shown.label", "Shown#label"],
  ["bind_call", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nclass Tin\n  def title = 1\n  def go = Shown.instance_method(:label).bind_call(self)\nend\n", "Tin.new.go", "Shown#label"],
  ["a class below", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nclass Tin < Box\n  def title = 1\nend\n", "Tin.new.label", "Shown#label"],
  ["a made class", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nTin = Struct.new(:title) do\n  include Shown\nend\n", "Tin.new(1).label", "Shown#label"],
  ["a made class, bare", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nTin = Struct.new(:title)\nTin.include(Shown)\n", "Tin.new(1).label", "Shown#label"],
  ["an instance variable's class", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nclass Tin\n  def title = 1\nend\nclass Run\n  def initialize = @k = Tin\n  def go = @k.include(Shown)\nend\n", "(Run.new.go; Tin.new.label)", "Shown#label"],
  ["refine", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nmodule Ref\n  refine Integer do\n    import_methods Shown\n    def title = 1\n  end\nend\nusing Ref\nclass Go\n  def go = 3.label\nend\n", "Go.new.go", "Go#go"],
  ["singleton holds it", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nclass Tin\n  class << self\n    include Shown\n    def title = 1\n  end\nend\n", "Tin.label", "Shown#label"],
  ["extends and includes", "module Shown\n  def label = title\nend\nclass Box\n  include Shown\n  def title = :s\nend\nclass Tin\n  extend Shown\n  def self.title = 1\nend\n", "Tin.label", "Shown#label"],
  ["module holds it, unnamed holder", "module Shown\n  def label = title\nend\nmodule Mid\n  include Shown\nend\nclass Box\n  include Mid\n  def title = :s\nend\nclass Tin\n  def title = 1\nend\nclass Run\n  def go(k) = k.include(Mid)\nend\n", "(Run.new.go(Tin); Tin.new.label)", "Shown#label"],
].freeze
