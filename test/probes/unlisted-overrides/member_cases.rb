# frozen_string_literal: true

# A class below a module answers with a member that no def shows, and a method
# of a module runs on an object that does not hold the module.
a = ->(tail) { "class A\n  def title = \"t\"\n  def label = title\nend\n#{tail}\n" }
m = ->(tail) { "module L\n  def title = \"t\"\n  def label = title\nend\n#{tail}\n" }
CASES = [
  ["control", a.(""), "A.new.label", "A#label"],
  ["def_delegator", a.("require \"forwardable\"\nclass B < A\n  extend Forwardable\n  def_delegator :num, :size, :title\n  def num = [1]\nend"), "B.new.label", "A#label"],
  ["struct includes", m.("B = Struct.new(:title) { include L }"), "B.new(1).label", "L#label"],
  ["struct class includes", m.("class B < Struct.new(:title)\n  include L\nend"), "B.new(1).label", "L#label"],
  ["data includes", m.("B = Data.define(:title) { include L }"), "B.new(title: 1).label", "L#label"],
  ["data class prepends", m.("class B < Data.define(:title)\n  include L\nend"), "B.new(title: 1).label", "L#label"],
  ["data parent, L below", m.("class P\n  include L\nend\nclass B < P\n  attr_reader :title\nend"), "B.new.label", "L#label"],
  ["struct member override", "class A < Struct.new(:n)\n  def title = \"t\"\n  def label = title\nend\nclass B < A\n  Struct.new(:title)\n  def n = 1\n  alias title n\nend\n", "B.new(3).label", "A#label"],
  ["bind_call", m.("class P\n  def title = 1\nend\nclass U\n  def go = L.instance_method(:label).bind_call(P.new.extend(L))\nend"), "U.new.go", "L#label"],
  ["module bound to any object", m.("class P\n  def title = 1\nend\nclass U\n  def go = L.instance_method(:label).bind_call(P.new)\nend"), "U.new.go", "L#label"]
].freeze
