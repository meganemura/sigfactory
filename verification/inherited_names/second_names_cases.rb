# frozen_string_literal: true

# A class or a module that is opened again under a second name, and one that const_missing gives.
Q = "class Q\n  def initialize = @x = 1\n  def got = @x\n  def zt = 1\n  def zgo = zt\n  def self.zs = 1\nend\nclass Zbase\n  def zt = 1\nend\nclass Zbelow < Zbase\n  def zgo = zt\nend\nmodule Zmix\n  def zt = 1\nend\nclass Zuse\n  include Zmix\n  def zgo = zt\nend\n"
NAMES = {
  "a constant" => ["Zk = %s\n", "Zk"],
  "a constant in a module" => ["module Zin\n  Zk = %s\nend\n", "Zin::Zk"],
  "a constant of a multiple write" => ["Zk, Zl = %s, 1\n", "Zk"],
  "a constant by an or-write" => ["Zk ||= %s\n", "Zk"],
  "a constant by a method" => ["def zpick = %s\nZk = zpick\n", "Zk"],
  "a constant by itself" => ["Zk = %s.itself\n", "Zk"],
  "a constant by tap" => ["Zk = %s.tap { 1 }\n", "Zk"],
  "a constant by a ternary" => ["Zk = ARGV.empty? ? %s : String\n", "Zk"],
  "a constant by const_get" => ["Zk = Object.const_get(:%s)\n", "Zk"],
  "a constant by const_set" => ["Object.const_set(:Zk, %s)\n", "Zk"],
  "a constant of a constant" => ["Zj = %s\nZk = Zj\n", "Zk"],
  "a write in parentheses" => ["p((Zk = %s))\n", "Zk"],
  "a write in a write" => ["Zk = Zj = %s\n", "Zk"],
  "an argument" => ["def zkeep(k) = Object.const_set('Z' + 'k', k)\nzkeep(%s)\n", "Zk"],
  "const_missing" => ["class Object\n  def self.const_missing(n) = n == :Zk ? %s : super\nend\n", "Zk"],
  "a deprecated one" => ["Zk = %s\nObject.deprecate_constant(:Zk)\n", "Zk"],
  "from an object's class" => ["Zk = %s.instance_method(:zt).owner\n", "Zk"],
  "the plain name (control)" => ["", "%s"]
}.freeze
BODIES = {
  "a def" => ["Q", "class", "def zt = 'a'", "Q.new.zgo", "Q#zgo"],
  "a write" => ["Q", "class", "def got\n    @x = 'a'\n    super rescue @x\n  end\n  def zput = @x = 'a'", "q = Q.new; q.zput; q.got", "Q@x"],
  "a def on the class" => ["Q", "class", "def self.zs = 'a'", "Q.zs", "Q.zs"],
  "a def above" => ["Zbase", "class", "def zt = 'a'", "Zbelow.new.zgo", "Zbelow#zgo"],
  "a def in a module" => ["Zmix", "module", "def zt = 'a'", "Zuse.new.zgo", "Zuse#zgo"]
}.freeze
CASES = NAMES.to_a.product(BODIES.to_a).map do |(way, (write, name)), (what, (owner, word, body, read, slot))|
  ["#{way}: #{what}", "#{Q}#{write.gsub("%s", owner)}#{word} #{name.sub("%s", owner)}\n  #{body}\nend\n", read, slot]
end.freeze
