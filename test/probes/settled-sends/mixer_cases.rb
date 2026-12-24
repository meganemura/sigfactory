# frozen_string_literal: true

# In the form of bin/probe. A send whose name the texts settle, where the settled name is one of Ruby's
# that replaces a method: a loop over a literal hash or list, a choice, and a
# rest parameter.
LOUD = "module Loud\n  def title = 1\nend\nclass Low\n  def title = 1\nend\n"
crate = "class Crate\n  def title = \"a\"\nend\n"
go = "Crate.new.title"
FORMS = {
  "key_right" => ["{ upcase: 1 }.each { |how, _| \"a\".send(how) }\n", go],
  "key_prepend" => ["{ prepend: Loud }.each { |how, mod| Crate.send(how, mod) }\n", go],
  "key_prepend_two" => ["{ prepend: Loud, include: Comparable }.each { |how, mod| Crate.send(how, mod) }\n", go],
  "key_prepend_public" => ["{ prepend: Loud }.each { |how, mod| Crate.public_send(how, mod) }\n", go],
  "key_prepend_text" => ["{ \"prepend\" => Loud }.each { |how, mod| Crate.send(how, mod) }\n", go],
  "key_prepend_pair" => ["{ prepend: Loud }.each_pair { |how, mod| Crate.send(how, mod) }\n", go],
  "key_prepend_held" => ["HOW = { prepend: Loud }.freeze\nHOW.each { |how, mod| Crate.send(how, mod) }\n", go],
  "key_prepend_keys" => ["{ prepend: Loud }.each_key { |how| Crate.send(how, Loud) }\n", go],
  "key_prepend_method" => ["{ prepend: Loud }.each { |how, mod| Crate.method(how).call(mod) }\n", go],
  "value_prepend" => ["{ Loud => :prepend }.each { |mod, how| Crate.send(how, mod) }\n", go],
  "list_prepend" => ["%i[prepend].each { |how| Crate.send(how, Loud) }\n", go],
  "list_prepend_pairs" => ["[[:prepend, Loud]].each { |how, mod| Crate.send(how, mod) }\n", go],
  "choice_prepend" => ["Crate.send(Loud ? :prepend : :include, Loud)\n", go],
  "choice_prepend_local" => ["how = Loud ? :prepend : :include\nCrate.send(how, Loud)\n", go],
  "rest_prepend" => ["def Crate.put(mod, *hows) = hows.each { |how| send(how, mod) }\nCrate.put(Loud, :prepend)\n", go],
  "argument_prepend" => ["class Mixer\n  def self.put(how, mod) = Crate.send(how, mod)\nend\nMixer.put(:prepend, Loud)\n", go],
  "key_define" => ["{ define_method: :title }.each { |how, name| Crate.send(how, name) { 1 } }\n", go],
  "key_define_strings" => ["{ class_eval: \"def title = 1\" }.each { |how, code| Crate.send(how, code) }\n", go],
  "key_alias" => ["class Crate\n  def size = 1\nend\n{ alias_method: %i[title size] }.each { |how, names| Crate.send(how, *names) }\n", go],
  "key_attr" => ["class Crate\n  def initialize = @title = 1\nend\n{ attr_reader: :title }.each { |how, name| Crate.send(how, name) }\n", go],
  "key_remove" => ["class Crate\n  include Loud\nend\n{ remove_method: :title }.each { |how, name| Crate.send(how, name) }\n", go],
  "key_include_below" => ["class Thin < Crate\nend\n{ include: Loud }.each { |how, mod| Thin.send(how, mod) }\n", "Thin.new.title"],
  "key_extend" => ["CRATE = Crate.new\n{ extend: Loud }.each { |how, mod| CRATE.send(how, mod) }\n", "CRATE.title"],
  "key_singleton" => ["CRATE = Crate.new\n{ define_singleton_method: :title }.each { |how, name| CRATE.send(how, name) { 1 } }\n", "CRATE.title"],
  "key_const_set" => ["class Crate\n  WORD = \"a\"\n  def word = WORD\nend\nCrate.send(:remove_const, :WORD)\n{ const_set: 1 }.each { |how, value| Crate.send(how, :WORD, value) }\n", "Crate.new.word", "Crate#word"],
  "key_ivar_set" => ["class Crate\n  def initialize = @word = \"a\"\n  def word = @word\nend\nCRATE = Crate.new\n{ instance_variable_set: 1 }.each { |how, value| CRATE.send(how, :@word, value) }\n", "CRATE.word", "Crate#word"],
  "list_include_below" => ["class Thin < Crate\nend\n%i[include].each { |how| Thin.send(how, Loud) }\n", "Thin.new.title"],
  "choice_include_below" => ["class Thin < Crate\nend\nThin.send(Loud ? :include : :extend, Loud)\n", "Thin.new.title"],
  "choice_include_local" => ["class Thin < Crate\nend\nhow = Loud ? :include : :extend\nThin.send(how, Loud)\n", "Thin.new.title"],
  "choice_include_def" => ["class Thin < Crate\nend\nclass Mixer\n  def how = Loud ? :include : :extend\n  def go = Thin.send(how, Loud)\nend\nMixer.new.go\n", "Thin.new.title"],
  "choice_include_ivar" => ["class Thin < Crate\nend\nclass Mixer\n  def initialize = @how = :include\n  def go = Thin.send(@how, Loud)\nend\nMixer.new.go\n", "Thin.new.title"],
  "constant_include" => ["class Thin < Crate\nend\nHOW = :include\nThin.send(HOW, Loud)\n", "Thin.new.title"],
  "constant_include_list" => ["class Thin < Crate\nend\nHOW = { below: :include }.freeze\nThin.send(HOW.fetch(:below), Loud)\n", "Thin.new.title"],
  "argument_include_below" => ["class Thin < Crate\nend\nclass Mixer\n  def self.put(how, mod) = Thin.send(how, mod)\nend\nMixer.put(:include, Loud)\n", "Thin.new.title"],
  "list_extend" => ["CRATE = Crate.new\n%i[extend].each { |how| CRATE.send(how, Loud) }\n", "CRATE.title"],
  "choice_extend" => ["CRATE = Crate.new\nCRATE.send(Loud ? :extend : :then, Loud)\n", "CRATE.title"],
  "argument_extend" => ["CRATE = Crate.new\nclass Mixer\n  def self.put(how, mod) = CRATE.send(how, mod)\nend\nMixer.put(:extend, Loud)\n", "CRATE.title"],
  "rest_extend" => ["CRATE = Crate.new\ndef CRATE.put(mod, *hows) = hows.each { |how| send(how, mod) }\nCRATE.put(Loud, :extend)\n", "CRATE.title"],
  "key_send" => ["{ send: :prepend }.each { |how, name| Crate.send(how, name, Loud) }\n", go]
}.freeze
only = ENV["ONLY"].to_s.split(",")
CASES = FORMS.select { |name, _| only.empty? || only.include?(name) }.map { |name, (source, value, target)| [name, LOUD + crate + source, value, target || "Crate#title"] }.freeze
