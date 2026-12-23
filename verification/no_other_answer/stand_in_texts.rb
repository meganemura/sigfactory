# frozen_string_literal: true

# Which texts StandIns takes for code that may make an object that claims
# another class. `held` is the safe answer. Run it with -Ilib in a checkout.
# Beside each text stands whether Ruby can make or hand out such an object.

require "sigfactory"
require "sigfactory/stand_ins"

CLASSES = ["ActiveSupport::OptionMerger", "Lone"].freeze
MIXED = ->(line) { "module Bounded\n  #{line}\nend\nLone.prepend(Bounded)\n" }
MAKES = {
  "code" => "Lone.new",
  "a name in a string" => "Object.const_get(\"Lone\")",
  "a name glued to a namespace" => "ActiveSupport\nx = \"\#{space}OptionMerger\".constantize",
  "a name after ::" => "ActiveSupport\nx = \"\#{space}::OptionMerger\".constantize",
  "code in pieces" => "eval(\"Lone.new(\" + given + \")\")",
  "code with a hole" => "eval(\"Lone.new(\#{given})\")",
  "code with a hole for a block" => "eval(\"Lone.new \#{given} end\")",
  "code in a format" => "eval(format(\"Lone.new(%s)\", given))",
  "code in a format with two" => "eval(\"Lone.new(%s, %s)\" % [1, 2])",
  "code in a list" => "eval([\"Lone.new(\", \"1\", \")\"].join)",
  "code that is replaced" => "eval(\"Lone.new(X\".sub(\"X\", \"1)\"))",
  "literals side by side" => "Object.const_get(\"Lo\" \"ne\")",
  "a list of words" => "%w[Lone].map(&:constantize)",
  "a class below" => "class Mine < Lone; end",
  "a template" => "<% Lone.new %>",
  "a module that keeps self" => MIXED.("def a = KEEP << self"),
  "a module with itself" => MIXED.("def a = KEEP << itself"),
  "a module with tap" => MIXED.("def a = tap { KEEP << _1 }"),
  "a module with then" => MIXED.("def a = then { KEEP << _1 }"),
  "a module with method" => MIXED.("def a = KEEP << method(:a).receiver"),
  "a module with dup" => MIXED.("def a = KEEP << dup"),
  "a module with freeze" => MIXED.("def a = KEEP << freeze"),
  "a module with extend" => MIXED.("def a = KEEP << extend(Other)"),
  "a module with send" => MIXED.("def a = KEEP << send(:itself)"),
  "a module with instance_exec" => MIXED.("def a = instance_exec(1) { |*| KEEP << itself }"),
  "a module with an alias" => MIXED.("alias a itself"),
  "a module with alias_method" => MIXED.("alias_method :a, :itself"),
  "a module with presence" => MIXED.("def a = KEEP << presence"),
  "a module with enum_for" => MIXED.("def a = KEEP << enum_for(:b)"),
  "a module with super" => MIXED.("def a = KEEP << super"),
  "a module with a method of the class" => MIXED.("def a = KEEP << merge!(1)"),
  "a module with a hook" => MIXED.("def self.prepended(base) = KEEP << base")
}.freeze
QUIET = {
  "a comment" => "# Lone.new",
  "prose" => "x = \"A Lone wolf\"",
  "a script" => "x = \"new Lone(function(a) {})\"",
  "a module that only counts" => MIXED.("def a = 1")
}.freeze
held = ->(text) { Sigfactory::StandIns.named?({ "a.rb" => text }, CLASSES) }
missed = MAKES.reject { |_, text| held.(text) }
puts "#{MAKES.size} texts that may, #{missed.size} missed; #{QUIET.size} that do not, #{QUIET.count { |_, text| held.(text) }} held"
missed.each_key { puts "MISS #{_1}" }
