# frozen_string_literal: true

# A module that code mixes into a value may answer ahead of a method of its
# name. It does not where no class of the project's own but Object stands
# above the value: main, or a new class with no superclass.
module MixedApart
  BASE = "class Base\n  def each = yield(1)\n  def first = \"t\"\nend\n"

  # Each way to mix in, with the call and the method to ask for.
  WAYS = {
    "main" => ["include Enumerable\n", "Base.new.first", "::Base#first"],
    "main, first" => ["include Enumerable\n#{BASE}", "Base.new.first", "::Base#first"],
    "self on main" => ["self.include Enumerable\n", "Base.new.first", "::Base#first"],
    "a new class" => ["ROW = Class.new.include(Enumerable)\n", "Base.new.first", "::Base#first"],
    "a new class, a class of the project below" => ["Row = Class.new.include(Enumerable)\nclass Low < Row\n  def first = \"low\"\nend\n", "Low.new.first", "::Low#first"],
    "a new class, super below" => ["Row = Class.new.include(Enumerable)\nclass Low < Row\n  def first = super\nend\n", "Low.new.first", "::Low#first"],
    "main, super" => ["include Enumerable\nclass Low\n  def first = super\nend\n", "Low.new.first", "::Low#first"],
    "main, a module" => ["module Quiet\n  def first = \"q\"\nend\nclass Low\n  include Quiet\nend\ninclude Enumerable\n", "Low.new.first", "::Quiet#first"],
    "main, a module that main has too" => ["module Quiet\n  def first = \"q\"\nend\ninclude Quiet\ninclude Enumerable\nclass Low\n  include Quiet\nend\n", "Low.new.first", "::Quiet#first"],
    "main, a method of BasicObject" => ["class BasicObject\n  def first = \"b\"\nend\ninclude Enumerable\n", "Object.new.first", "::BasicObject#first"],
    "main, a def at the top" => ["def first = \"top\"\ninclude Enumerable\n", "send(:first)", "::Object#first"],
    "main, a class method" => ["class Low\n  def self.first = \"low\"\nend\ninclude Enumerable\n", "Low.first", "::Low.first"],
    "main, a class method through a module" => ["module Quiet\n  def first = \"q\"\nend\nclass Low\n  extend Quiet\nend\ninclude Enumerable\n", "Low.first", "::Quiet#first"],
    "a text run in the class" => ["", "Low.new.first", "::Base#first", "class Low < Base\nend\nLow.class_eval(File.read(File.join(__dir__, \"mix.rb\")))\n"],
    "a text run in the class by instance_eval" => ["", "Low.new.first", "::Base#first", "class Low < Base\nend\nLow.instance_eval(File.read(File.join(__dir__, \"mix.rb\")))\n"],
    "include of the project's own" => ["def include(mod) = Low.prepend(mod)\nclass Low < Base\nend\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "Class.new of the project's own" => ["class Low < Base\nend\ndef Class.new(*) = Low\nClass.new.prepend(Enumerable)\n", "Low.new.first", "::Base#first"],
    "include of main's own" => ["class Low < Base\nend\ndef self.include(one) = Low.prepend(one)\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "include of main's own by define_singleton_method" => ["class Low < Base\nend\ndefine_singleton_method(:include) { |one| Low.prepend(one) }\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "include of main's own by a computed name" => ["class Low < Base\nend\ndefine_singleton_method([\"in\", \"clude\"].join) { |one| Low.prepend(one) }\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "include of main's own in its singleton class" => ["class Low < Base\nend\nclass << self\n  def include(one) = Low.prepend(one)\nend\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "include of main's own by an alias" => ["class Low < Base\nend\ndef self.bring(one) = Low.prepend(one)\nsingleton_class.alias_method :include, :bring\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "include of main's own by a module" => ["class Low < Base\nend\nmodule Way\n  def include(one) = Low.prepend(one)\nend\nsingleton_class.prepend Way\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "extend of main's own" => ["class Low < Base\nend\ndef self.extend(one) = Low.prepend(one)\nextend Enumerable\n", "Low.new.first", "::Base#first"],
    "Class.new of the project's own, include" => ["class Low < Base\n  def initialize = super()\nend\ndef Class.new(*) = Low\nClass.new.include(Enumerable)\n", "Low.new.first", "::Base#first"],
    "Class written as a constant" => ["class Low < Base\nend\nmodule Shop\n  Class = Struct.new(:new).new(::Low)\n  Class.new.prepend(Enumerable)\nend\n", "Low.new.first", "::Base#first"],
    "a new class below" => ["Class.new(Base).include(Enumerable).new.then { ROW = _1 }\n", "ROW.first", "::Base#first"],
    "a new class whose block mixes in" => ["ROW = Class.new(Base) { include Enumerable }\n", "ROW.new.first", "::Base#first"],
    "a module with a hook of its own" => ["class Note < Base\n  def initialize = super()\nend\ndef Enumerable.append_features(one) = super(Note)\ninclude Enumerable\n", "Note.new.first", "::Base#first"],
    "a module with an included hook" => ["class Low < Base\nend\ndef Enumerable.included(one) = Low.prepend(self)\ninclude Enumerable\n", "Low.new.first", "::Base#first"],
    "a class named Class in a module" => ["class Low < Base\nend\nmodule Shop\n  class Class\n    def self.new = ::Low\n  end\n  Class.new.include(Enumerable)\nend\n", "Low.new.first", "::Base#first"],
    "RSpec's configuration of a class that is handed on" => ["class Low < Base\nend\nmodule RSpec\n  def self.configure\n    yield Struct.new(:one) { def include(mod) = one.prepend(mod) }.new(Low)\n  end\nend\nRSpec.configure { |config| config.include Enumerable }\n", "Low.new.first", "::Base#first"],
    "RSpec of the project's own" => ["class Low < Base\nend\nmodule RSpec\n  def self.configure = yield(Low)\nend\nRSpec.configure { |config| config.include Enumerable }\n", "Low.new.first", "::Base#first"],
    "a configuration of another library" => ["class Low < Base\nend\nmodule Setup\n  def self.configure = yield(Low)\nend\nSetup.configure { |config| config.include Enumerable }\n", "Low.new.first", "::Base#first"]
  }.freeze

  def self.cases
    WAYS.map do |name, (text, expression, target, late)|
      source = text.include?(BASE) ? text : "#{BASE}#{text}"
      files = { "probe.rb" => source + late.to_s }
      files["mix.rb"] = "include Enumerable\n" if late
      [name, late ? files : source, expression, target]
    end
  end
end
CASES = MixedApart.cases
