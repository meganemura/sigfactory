# frozen_string_literal: true

# A module made with a block has no name, so the text says by its mixer whose
# method its def is: the object's own after `extend` or in the singleton
# class, an object's of the class after `include`, and any class's where the
# module goes through a name. The call below reads the inherited `size`.
MIXED = "Module.new { def size = \"late\" }"
OWN = {
  "singleton_class.include" => "singleton_class.include(#{MIXED})",
  "singleton_class.prepend" => "singleton_class.prepend(#{MIXED})",
  "singleton_class.extend and its own" => "singleton_class.include(#{MIXED})\n  singleton_class.extend(Module.new { def other = 1 })",
  "extend" => "extend(#{MIXED})",
  "self.extend" => "self.extend(#{MIXED})",
  "extend of two" => "extend(Module.new { def other = 1 }, #{MIXED})",
  "extend with define_method" => "extend(Module.new { define_method(:size) { \"late\" } })",
  "send of include" => "singleton_class.send(:include, #{MIXED})",
  "a local" => "late = #{MIXED}\n  singleton_class.include(late)",
  "a local, extended" => "late = #{MIXED}\n  extend(late)",
  "a constant" => "LATE = #{MIXED}\n  extend(LATE)",
  "a body on the singleton class" => "singleton_class.class_eval { include(#{MIXED}) }",
  "class << self" => "class << self\n    include(#{MIXED})\n  end",
  "tapped" => "tap { |it| it.extend(#{MIXED}) }",
  "under a condition" => "extend(#{MIXED}) if name"
}.freeze
OUTSIDE = {
  "singleton_class.include from outside" => "Small.singleton_class.include(#{MIXED})",
  "extend from outside" => "Small.extend(#{MIXED})",
  "extend in another class" => "class Other\n  Small.extend(#{MIXED})\nend",
  "extend_object" => "#{MIXED}.send(:extend_object, Small)",
  "a method that makes one" => "class Maker\n  def self.late = #{MIXED}\nend\nSmall.extend(Maker.late)",
  "a method that mixes one" => "class Maker\n  def self.mix(one) = one.extend(#{MIXED})\nend\nMaker.mix(Small)"
}.freeze

base = "class Base\n  def self.size = 1\nend\n"
call = "class Use\n  def go = Small.size\nend\n"
CASES = [
  ["nothing mixed in", "#{base}class Small < Base\nend\n#{call}", "Use.new.go", "Use#go"],
  ["a module for the objects", "#{base}class Small < Base\n  include(#{MIXED})\nend\n#{call}", "Use.new.go", "Use#go"],
  *OWN.map { |name, line| [name, "#{base}class Small < Base\n  #{line}\nend\n#{call}", "Use.new.go", "Use#go"] },
  *OUTSIDE.map { |name, line| [name, "#{base}class Small < Base\nend\n#{line}\n#{call}", "Use.new.go", "Use#go"] },
  ["an object of the class", "class Base\n  def size = 1\nend\nclass Small < Base\n  include(#{MIXED})\nend\nclass Use\n  def go = Small.new.size\nend\n", "Use.new.go", "Use#go"],
  ["one object", "class Base\n  def size = 1\nend\nclass Small < Base\nend\nclass Use\n  def go\n    one = Small.new\n    one.extend(#{MIXED})\n    one.size\n  end\nend\n", "Use.new.go", "Use#go"],
  ["a class's own objects, extended", "class Base\n  def size = 1\nend\nclass Small < Base\n  extend(#{MIXED})\nend\nclass Use\n  def go = Small.new.size\nend\n", "Use.new.go", "Use#go"]
].freeze
