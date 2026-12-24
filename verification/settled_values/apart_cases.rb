# frozen_string_literal: true

# `include Enumerable` on main, or on a new class, stands apart from the
# classes of the project, so `Sheet#first` keeps its type. Each form runs the
# same words on a class below Sheet. In the form of bin/probe.
BASE = "class Sheet\n  def each = yield(\"x\")\n  def first = 1\nend\nclass Note < Sheet\nend\n"
FORMS = {
  "right, main" => ["include Enumerable\n", "Sheet.new.first"],
  "right, a new class" => ["ROW = Class.new.include(Enumerable)\n", "Sheet.new.first"],
  "a def at the top" => ["def take = include(Enumerable)\nclass Note\n  take\nend\n", "Note.new.first"],
  "a proc at the top" => ["TAKE = proc { include Enumerable }\nNote.class_exec(&TAKE)\n", "Note.new.first"],
  "a new class with its class by a splat" => ["ROW = Class.new(*[Note]).include(Enumerable)\n", "ROW.new.first"],
  "a local at the top" => ["here = Note\nhere.include Enumerable\n", "Note.new.first"],
  "main given a method" => ["def self.include(one) = Note.include(one)\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by define_singleton_method" => ["define_singleton_method(:include) { |one| Note.include(one) }\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by a computed name" => ["define_singleton_method([\"in\", \"clude\"].join) { |one| Note.include(one) }\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by a module" => ["module Way\n  def include(one) = Note.include(one)\nend\nsingleton_class.prepend Way\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by a gem's module" => ["require \"forwardable\"\nsingleton_class.extend Forwardable\nsingleton_class.def_delegator \"Note\", :include\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by its singleton" => ["class << self\n  def include(one) = Note.include(one)\nend\ninclude Enumerable\n", "Note.new.first"],
  "main given a method by an alias" => ["def self.bring(one) = Note.include(one)\nsingleton_class.alias_method :include, :bring\ninclude Enumerable\n", "Note.new.first"],
  "a hook" => ["def Enumerable.included(one)\n  Note.include(self) unless one <= Sheet\nend\ninclude Enumerable\n", "Note.new.first"],
  "a hook, append_features" => ["def Enumerable.append_features(one)\n  super(Note)\nend\ninclude Enumerable\n", "Note.new.first"],
  "a hook of every module" => ["class Module\n  def included(one)\n    Note.class_exec(self) { |each| include each } unless one <= Sheet\n  end\nend\ninclude Enumerable\n", "Note.new.first"],
  "a new class, inherited" => ["Row = Class.new.include(Enumerable)\nclass Low < Row\n  def each = yield(\"x\")\nend\n", "Sheet.new.first"],
  "a Class.new of the app's" => ["def Class.new(*) = Note\nClass.new.include(Enumerable)\n", "Note.new.first"],
  "a Class of the app's" => ["module Shop\n  class Class\n    def self.new = ::Note\n  end\n  Class.new.include(Enumerable)\nend\n", "Note.new.first"],
  "a Class written as a constant" => ["module Shop\n  Class = Struct.new(:new).new(::Note)\n  Class.new.include(Enumerable)\nend\n", "Note.new.first"],
  "a file run in the class by a method object" => [["include Enumerable\n", "Note.method(:class_eval).call(File.read(File.join(__dir__, \"mix.rb\")))\n"], "Note.new.first"],
  "a file run in the class by a name" => [["include Enumerable\n", "Note.public_send(:class_eval, File.read(File.join(__dir__, \"mix.rb\")))\n"], "Note.new.first"],
  "a file run in the class by a binding" => [["include Enumerable\n", "Note.class_exec { binding }.eval(File.read(File.join(__dir__, \"mix.rb\")))\n"], "Note.new.first"],
  "a file loaded into a module" => [["include Enumerable\n", "load File.join(__dir__, \"mix.rb\"), true\n"], "Sheet.new.first"],
  "RSpec, a class handed on" => ["module RSpec\n  def self.configure\n    yield Struct.new(:one) { def include(mod) = one.include(mod) }.new(Note)\n  end\nend\nRSpec.configure { |config| config.include Enumerable }\n", "Note.new.first"]
}.freeze
CASES = FORMS.map do |name, (text, run)|
  files = text.is_a?(Array) ? { "mix.rb" => text.first, "probe.rb" => "#{BASE}#{text.last}" } : "#{BASE}#{text}"
  [name, files, run, "Sheet#first"]
end.freeze
