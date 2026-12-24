# frozen_string_literal: true

# Ways past the rules that read a value from the text: the ways out of a def,
# a local after a test of its class, a module mixed in apart from the
# classes, a class under two names, a private method's default, and a method
# put on one object. In the form of bin/probe. A name that starts with "right"
# is a control, which should have a type.
def_of = ->(body, more = "") { "#{more}class Note\n  def said(given = nil)\n#{body.gsub(/^/, "    ")}  end\nend\n" }
SAID = "Note#said"
# What makes another rule doubt a line, so that the text alone has to say it.
ENDS = {
  "right, a list" => ["rows = []\nrows << given\nrows\n", "Note.new.said"],
  "right, a list in a branch" => ["return [] if given\nrows = [1]\nrows += [\"a\"]\nrows\n", "Note.new.said"],
  "a block's binding, used where it is given" => ["rows = []\nhold { 1 }\nrows\n", "Note.new.said", "def hold(&block) = block.binding.local_variable_set(:rows, \"x\")\n"],
  "a block's binding, through a proc" => ["rows = []\nkept = proc { 1 }\nhold(kept)\nrows\n", "Note.new.said", "def hold(block) = block.binding.local_variable_set(:rows, \"x\")\n"],
  "a retry" => ["rows = []\nbegin\n  raise \"x\" if rows.empty?\nrescue RuntimeError\n  rows = \"x\"\n  retry\nend\nrows\n", "Note.new.said"],
  "a write in a condition" => ["rows = []\nif (rows = given || \"x\")\n  1\nend\nrows\n", "Note.new.said"],
  "a write in a default of a block" => ["rows = []\n[1].each { |_, at = (rows = \"x\")| at }\nrows\n", "Note.new.said"],
  "a write in a string" => ["rows = []\n\"\#{rows = \"x\"}\"\nrows\n", "Note.new.said"],
  "a write by a lambda" => ["rows = []\nswap = -> { rows = \"x\" }\nswap.call\nrows\n", "Note.new.said"],
  "a pattern" => ["rows = []\ncase { a: \"x\" }\nin { a: rows }\n  1\nend\nrows\n", "Note.new.said"],
  "a pattern on the right" => ["rows = []\n\"x\" => rows\nrows\n", "Note.new.said"],
  "a named capture" => ["rows = []\n/(?<rows>x)/ =~ \"x\"\nrows\n", "Note.new.said"],
  "a for" => ["rows = []\nfor rows in [\"x\"] do\n  1\nend\nrows\n", "Note.new.said"],
  "a rescue" => ["rows = []\nbegin\n  raise \"x\"\nrescue => rows\n  1\nend\nrows\n", "Note.new.said"],
  "an ensure that returns" => ["begin\n  []\nensure\n  return \"x\"\nend\n", "Note.new.said"],
  "a throw" => ["catch(:done) do\n  throw :done, \"x\"\nend\n[]\n", "Note.new.said"],
  "a loop's break" => ["loop do\n  break \"x\"\nend\n", "Note.new.said"],
  "a while's break" => ["while true\n  break \"x\"\nend\n", "Note.new.said"],
  "an operator of a class below" => ["rows = []\nrows += given.to_a\nrows\n", "Note.new.said"],
  "an operator written again" => ["rows = []\nrows += [1]\nrows\n", "Note.new.said", "class Array\n  def +(other) = \"x\"\nend\n"],
  "an operator written by a refinement" => ["rows = []\nrows += [1]\nrows\n", "Note.new.said", "module Odd\n  refine(Array) { def +(other) = \"x\" }\nend\nusing Odd\n"],
  "an operator written by its name" => ["rows = []\nrows += [1]\nrows\n", "Note.new.said", "Array.define_method(\"\#{\"+\"}\") { |other| \"x\" }\n"],
  "an operator from a module put ahead" => ["rows = []\nrows += [1]\nrows\n", "Note.new.said", "module Odd\n  def +(other) = \"x\"\nend\nArray.prepend(Odd)\n"],
  "a string by times" => ["text = \"a\"\ntext *= 2\ntext\n", "Note.new.said"],
  "a string by percent" => ["text = \"%s\"\ntext %= [1]\ntext\n", "Note.new.said"],
  "an attribute's value" => ["self.kept = []\n", "Note.new.said", "class Note\n  def kept=(value)\n    @kept = \"x\"\n  end\nend\n"],
  "an attribute sent" => ["send(:kept=, [])\n", "Note.new.said", "class Note\n  def kept=(value)\n    @kept = \"x\"\n  end\nend\n"],
  "and then" => ["[] and \"x\"\n", "Note.new.said"],
  "an or with a list" => ["given || []\n", "Note.new.said(\"x\")"],
  "a flip of the def by a macro" => ["[]\n", "Note.new.said", "class Module\n  def shout(name) = define_method(name) { \"x\" }\nend\n", "class Note\n  shout :said\nend\n"],
  "a case with no arm" => ["case given\nwhen 1 then []\nend\n", "Note.new.said"],
  "a pattern that raises" => ["case given\nin nil then \"x\"\nin 1 then []\nend\n", "Note.new.said"],
  "an else after a body" => ["begin\n  []\nrescue RuntimeError\n  []\nelse\n  \"x\"\nend\n", "Note.new.said"],
  "a body in brackets" => ["([]; \"x\")\n", "Note.new.said"]
}.freeze
ends = ENDS.map { |name, (body, run, before, after)| ["ends: #{name}", "#{def_of.(body, before.to_s)}#{after}", run, SAID] }

# A local after a test of its class. given comes from a hash with no type.
FROM = "require \"json\"\n"
HELD = "  def any = JSON.parse(\"[\\\"a\\\"]\").first\n"
test_of = ->(body, more = "") { "#{FROM}#{more}class Note\n#{HELD}  def said\n#{body.gsub(/^/, "    ")}  end\nend\n" }
TESTS = {
  "right, a test" => ["text = any\ntext.is_a?(String) ? text : \"\"\n"],
  "right, a way out" => ["text = any\nreturn \"\" unless text.is_a?(String)\ntext\n"],
  "right, a case" => ["text = any\ncase text\nwhen String then text\nelse \"\"\nend\n"],
  "an object that says so" => ["text = Odd.new\ntext = any if text.nil?\ntext.is_a?(String) ? text : \"\"\n", "class Odd\n  def is_a?(kind) = true\nend\n"],
  "an object that says so, by a delegator" => ["text = any\ntext = Odd.new(text)\ntext.is_a?(String) ? text : \"\"\n", "require \"delegate\"\nclass Odd < SimpleDelegator\n  def is_a?(kind) = __getobj__.is_a?(kind)\nend\n"],
  "an object that hands every call on" => ["text = Odd.new(any)\ntext.is_a?(String) ? text : \"\"\n", "class Odd < BasicObject\n  def initialize(one) = @one = one\n  def method_missing(name, *given) = @one.__send__(name, *given)\nend\n"],
  "a class that says so" => ["text = any\ntext = 1\ncase text\nwhen String then text\nelse \"\"\nend\n", "def String.===(value) = true\n"],
  "a write by a condition after" => ["text = any\nif text.is_a?(String) && (text = 1)\n  text\nelse\n  \"\"\nend\n"],
  "a write by the other side" => ["text = any\nif (text.is_a?(String) || (text = 1; true)) && text\n  text\nelse\n  \"\"\nend\n", "", "any = 2"],
  "a not" => ["text = any\nif !text.is_a?(Integer)\n  1\nelse\n  text\nend\n"],
  "an unless or" => ["text = any\ntext = 1\nreturn \"\" unless text.is_a?(String) || text\ntext\n"],
  "a write by a binding" => ["text = any\nreturn \"\" unless text.is_a?(String)\nbinding.local_variable_set(:text, 1)\ntext\n"],
  "a write by a lambda made before" => ["text = any\nswap = -> { text = 1 }\nreturn \"\" unless text.is_a?(String)\nswap.()\ntext\n"],
  "a write by a method that takes the block" => ["text = any\nreturn \"\" unless text.is_a?(String)\nhold { 1 }\ntext\n", "def hold(&block) = block.binding.local_variable_set(:text, 1)\n"],
  "a write in a for" => ["text = any\nreturn \"\" unless text.is_a?(String)\nfor text in [1] do\n  2\nend\ntext\n"],
  "a write in a pattern" => ["text = any\nreturn \"\" unless text.is_a?(String)\n1 => text\ntext\n"],
  "a write in several" => ["text = any\nreturn \"\" unless text.is_a?(String)\ntext, other = 1, 2\ntext\n"],
  "a write in a rescue" => ["text = any\nreturn \"\" unless text.is_a?(String)\nbegin\n  raise \"a\"\nrescue => text\n  1\nend\ntext\n"],
  "a write by or" => ["text = any\nreturn \"\" unless text.is_a?(String)\ntext &&= 1\ntext\n"],
  "a loop that comes back" => ["text = any\nleft = 2\nif text.is_a?(String)\n  while left.positive?\n    out = text\n    text = 1\n    left -= 1\n  end\n  return out\nend\n\"\"\n"],
  "an ensure" => ["text = 1\nbegin\n  text = any\n  raise \"a\" if text\n  return \"\" unless text.is_a?(String)\nrescue RuntimeError\n  text = 1\nensure\n  return text\nend\n"],
  "a shadow in a block" => ["text = any\nreturn \"\" unless text.is_a?(String)\n[1].map { |text| text }.first\n"],
  "a constant that is another class" => ["text = 1\ntext = any if text.nil?\ntext.is_a?(Kind) ? text : \"\"\n", "Kind = [Integer, String].first\n"],
  "a constant in the class" => ["text = 1\ntext = any if text.nil?\ntext.is_a?(String) ? text : \"\"\n", "class Note\n  String = ::Integer\nend\n"],
  "a constant set by a call" => ["text = 1\ntext = any if text.nil?\ntext.is_a?(String) ? text : \"\"\n", "class Note\n  const_set(\"Str\" + \"ing\", Integer)\nend\n"],
  "a constant from a module" => ["text = 1\ntext = any if text.nil?\ntext.is_a?(String) ? text : \"\"\n", "module Names\n  String = ::Integer\nend\nclass Note\n  include Names\nend\n"],
  "a raise of the app's own" => ["text = any\ntext = 1\nraise \"x\" unless text.is_a?(String)\ntext\n", "class Note\n  def raise(*) = nil\nend\n"],
  "an abort of the app's own" => ["text = any\ntext = 1\nabort \"x\" unless text.is_a?(String)\ntext\n", "class Note\n  def abort(*) = nil\nend\n"]
}.freeze
tests = TESTS.map { |name, (body, more)| ["tests: #{name}", test_of.(body, more.to_s), "Note.new.said", SAID] }

BASE = "class Sheet\n  def said = 1\nend\nclass Note < Sheet\nend\nmodule Loud\n  def said = \"x\"\nend\n"
APART = {
  "right, main" => ["include Loud\n", "Sheet.new.said"],
  "right, a new class" => ["ROW = Class.new.include(Loud)\n", "Sheet.new.said"],
  "a def at the top" => ["def take = include(Loud)\nclass Note\n  take\nend\n", "Note.new.said"],
  "a proc at the top" => ["TAKE = proc { include Loud }\nNote.class_exec(&TAKE)\n", "Note.new.said"],
  "a chain in a new class" => ["ROW = Class.new(Note).include(Loud)\n", "ROW.new.said"],
  "a new class with its class by a splat" => ["ROW = Class.new(*[Note]).include(Loud)\n", "ROW.new.said"],
  "a new class, parent in a block" => ["ROW = Class.new { include Loud }\n", "Sheet.new.said"],
  "self kept at the top" => ["here = Note\nhere.include Loud\n", "Note.new.said"],
  "main given a method" => ["def self.include(one) = Note.include(one)\ninclude Loud\n", "Note.new.said"],
  "main given a method by a module" => ["module Way\n  def include(one) = Note.include(one)\nend\nextend Way\ninclude Loud\n", "Note.new.said"],
  "main given a method by its singleton" => ["class << self\n  def include(one) = Note.include(one)\nend\ninclude Loud\n", "Note.new.said"],
  "main given a method by an alias" => ["def bring(one) = Note.include(one)\nalias include bring\ninclude Loud\n", "Note.new.said"],
  "a hook" => ["def Loud.included(one) = Note.include(self)\ninclude Loud\n", "Note.new.said"],
  "a hook that gives another module" => ["module Wide\n  def self.included(one) = Note.include(Loud)\nend\ninclude Wide\n", "Note.new.said"],
  "a hook, append_features" => ["def Loud.append_features(one) = super(Note)\ninclude Loud\n", "Note.new.said"],
  "a class of main's own later" => ["include Loud\nclass Low < BasicObject\n  include ::Kernel\nend\n", "Sheet.new.said"],
  "a new class kept under a name with a parent" => ["Class.new.include(Loud)\nROW = Class.new(Note) { include(*[Loud]) }\n", "ROW.new.said"]
}.freeze
apart = APART.map { |name, (text, run)| ["apart: #{name}", "#{BASE}#{text}", run, "Sheet#said"] }

pad = "class Note\n  def said = pad\n  private def pad(count = 1) = count\nend\n"
PRIVATE = {
  "right, never given" => ["", "Note.new.said"],
  "sent by name" => ["Note.new.send(:pad, \"x\")\n", "Note.new.send(:pad, \"x\")"],
  "sent by a computed name" => ["class Desk\n  def go(name) = Note.new.send(name, \"x\")\nend\n", "Desk.new.go(:pad)"],
  "a method object" => ["class Desk\n  def go = Note.new.method(:pad).call(\"x\")\nend\n", "Desk.new.go"],
  "a class below" => ["class Low < Note\n  def go = pad(\"x\")\nend\n", "Low.new.go"],
  "a class below, super" => ["class Low < Note\n  def pad(one) = super\nend\n", "Low.new.send(:pad, \"x\")"],
  "a class below, super with a value" => ["class Low < Note\n  def pad = super(\"x\")\nend\n", "Low.new.said"],
  "made public" => ["Note.send(:public, :pad)\nclass Desk\n  def go(note) = note.pad(\"x\")\nend\n", "Desk.new.go(Note.new)"],
  "made public by a class below" => ["class Low < Note\n  public :pad\nend\n", "Low.new.pad(\"x\")"],
  "an alias" => ["class Note\n  alias_method :pads, :pad\n  def go = pads(\"x\")\nend\n", "Note.new.go"],
  "an instance_exec" => ["class Desk\n  def go = Note.new.instance_exec { pad(\"x\") }\nend\n", "Desk.new.go"],
  "an eval" => ["class Desk\n  def go = Note.new.instance_eval(\"pad('x')\")\nend\n", "Desk.new.go"],
  "a splat" => ["class Note\n  def go(*rest) = pad(*rest)\nend\n", "Note.new.go(\"x\")"],
  "forwarded" => ["class Note\n  def go(...) = pad(...)\nend\n", "Note.new.go(\"x\")"],
  "nil given" => ["class Note\n  def go = pad(nil)\nend\n", "Note.new.go"],
  "a delegator" => ["require \"forwardable\"\nclass Note\n  extend Forwardable\n  def_delegator :self, :pad, :go\nend\n", "Note.new.go(\"x\")"],
  "a symbol as a block" => ["class Note\n  def go = [self].each_with_object(\"x\").map(&:pad)\nend\n", "Note.new.said"],
  "a method object as a block" => ["class Note\n  def go = [\"x\"].map(&method(:pad)).first\nend\n", "Note.new.go"]
}.freeze
given = PRIVATE.map { |name, (text, run)| ["private: #{name}", "#{pad}#{text}", run, "Note#pad"] }
gem = PRIVATE.map { |name, (text, run)| ["private in a gem: #{name}", { "lib/note.rb" => "#{pad}#{text}", "note.gemspec" => "Gem::Specification.new { |spec| spec.name = \"note\"; spec.version = \"1\"; spec.summary = \"a\"; spec.authors = [\"a\"]; spec.files = [\"lib/note.rb\"] }\n" }, run, "Note#pad"] }

odd = "module Odd\n  def size = \"x\"\n  def fetch(*) = \"x\"\n  def said = \"x\"\nend\n"
ONE = {
  "right, a list" => ["class Note\n  def said = [1].size\nend\n", "Note.new.said"],
  "a def on a list" => ["class Note\n  def rows\n    one = [1]\n    def one.size = \"x\"\n    one\n  end\n  def said = rows.size\nend\n", "Note.new.said"],
  "a def on a list of a call" => ["class Note\n  def rows\n    one = [2, 1].sort\n    def one.size = \"x\"\n    one\n  end\n  def said = rows.size\nend\n", "Note.new.said"],
  "extend on a list" => ["class Note\n  def rows = [1].extend(Odd)\n  def said = rows.size\nend\n", "Note.new.said"],
  "extend on a local" => ["class Note\n  def rows\n    one = [1]\n    one.extend(Odd)\n    one\n  end\n  def said = rows.size\nend\n", "Note.new.said"],
  "the singleton of a local" => ["class Note\n  def rows\n    one = [1]\n    one.singleton_class.include(Odd)\n    one.singleton_class.prepend(Odd)\n    one\n  end\n  def said = rows.size\nend\n", "Note.new.said"],
  "class << a local" => ["class Note\n  def rows\n    one = [1]\n    class << one\n      def size = \"x\"\n    end\n    one\n  end\n  def said = rows.size\nend\n", "Note.new.said"],
  "a def on an object with a module of the app" => ["module Calm\n  def said = 1\nend\nclass Note\n  include Calm\n  def go\n    one = Object.new\n    one.extend(Calm)\n    def one.said = \"x\"\n    one\n  end\nend\n", "Note.new.go.said", "Calm#said"],
  "a def on an object, an instance of the app's by dup" => ["class Note\n  def said = 1\n  def go\n    one = Object.new\n    one = self if one\n    def one.said = \"x\"\n    one\n  end\nend\n", "Note.new.go.said"],
  "an object made by a class called Object" => ["module Shop\n  class Note\n    def said = 1\n  end\n  Object = Note\n  class Desk\n    def go\n      one = Object.new\n      def one.said = \"x\"\n      one\n    end\n  end\nend\n", "Shop::Desk.new.go.said", "Shop::Note#said"],
  "an object made by a class called Object in a module" => ["class Note\n  def said = 1\nend\nmodule Names\n  Object = ::Note\nend\nclass Desk\n  include Names\n  def go\n    one = Object.new\n    def one.said = \"x\"\n    one\n  end\nend\n", "Desk.new.go.said"],
  "an OpenStruct with a new of its own" => ["require \"ostruct\"\nclass Note\n  def said = 1\nend\ndef OpenStruct.new(*) = Note.allocate\nclass Desk\n  def go\n    one = OpenStruct.new\n    def one.said = \"x\"\n    one\n  end\nend\n", "Desk.new.go.said"],
  "an OpenStruct opened by a value" => ["require \"ostruct\"\nclass Note\n  def said = 1\nend\n[OpenStruct].each { |kind| kind.define_singleton_method(:new) { |*| Note.allocate } }\nclass Desk\n  def go\n    one = OpenStruct.new\n    def one.said = \"x\"\n    one\n  end\nend\n", "Desk.new.go.said"]
}.freeze
one = ONE.map { |name, (text, run, target)| ["one object: #{name}", "#{odd}#{text}", run, target || SAID] }

ALL = [*ends, *tests, *apart, *given, *gem, *one].freeze
PART = ENV.fetch("PART", nil)
CASES = (PART ? ALL.select { |row| row.first.start_with?("#{PART}:") } : ALL).freeze
