# frozen_string_literal: true

# Which of the libraries' classes hold objects that answer an app's private
# method: the forms of a library and an app where the reader of the classes
# above (ClassesAbove) says something about a library's call on its own self.
# Ruby runs each form and says whether the call reaches the method, and
# sigfactory says whether it counts the call. A form that Ruby reaches and
# sigfactory leaves out is a MISS.
#
# bundle exec ruby -I<checkout>/lib above_forms.rb

require "tmpdir"
require "open3"
require "sigfactory/given_names"
require "sigfactory/library_calls"
require "sigfactory/classes_above"
require "sigfactory/reflect"

SEND = "def visit(name, a, b) = send(TABLE[name], a, b)"
TABLE = "TABLE = Hash.new { |_, name| name }\n"
SHELF = "  def go = 1\n  private\n  def refused(side, row) = $got = [side, row].tap { [1].public_send(side, 0) }\n"
def shelf(above = "") = "class Shelf#{above}\n#{SHELF}end\n"
# name => [library's text, app's texts, the object whose visit runs]
FORMS = {
  "control: no relation" => ["class Visitor; #{SEND}; end", shelf, "Visitor.new"],
  "above" => ["class Visitor; #{SEND}; end", shelf(" < Visitor"), "Shelf.new"],
  "two above" => ["class Visitor; #{SEND}; end\nclass Mid < Visitor; end", shelf(" < Mid"), "Shelf.new"],
  "below: the library's class inherits from the app's" => ["class Visitor < Shelf; #{SEND}; end", shelf, "Visitor.new"],
  "below by a computed superclass" => ["PARENT = \"Shelf\"\nclass Visitor < Object.const_get(PARENT); #{SEND}; end", shelf, "Visitor.new"],
  "below, two steps" => ["class Mid < Shelf; end\nclass Visitor < Mid; #{SEND}; end", shelf, "Visitor.new"],
  "below, and the app inherits again" => ["class Visitor < Shelf; #{SEND}; end", "#{shelf}class Low < Visitor; end\n", "Low.new"],
  "opened by a second name" => ["class Visitor; end\nWalker = Visitor\nclass Walker; #{SEND}; end", shelf(" < Visitor"), "Shelf.new"],
  "opened by a second name, const_set" => ["class Visitor; end\nObject.const_set(:Walker, Visitor)\nclass Walker; #{SEND}; end", shelf(" < Visitor"), "Shelf.new"],
  "opened by a second name in a module" => ["class Visitor; end\nmodule Kit; Walker = ::Visitor; end\nclass Kit::Walker; #{SEND}; end", shelf(" < Visitor"), "Shelf.new"],
  "a second name in the app" => ["class Visitor; #{SEND}; end\nWalker = Visitor", shelf(" < Walker"), "Shelf.new"],
  "const_missing gives the class" => ["class Visitor; #{SEND}; end\nmodule Kit; def self.const_missing(name) = Visitor; end\nmodule Other; class Walker; end; end", shelf(" < Kit::Walker"), "Shelf.new"],
  "a computed const_set" => ["class Visitor; #{SEND}; end\nmodule Kit; const_set([\"Wal\", \"ker\"].join, Visitor); end\nmodule Other; class Walker; end; end", "include Kit\n#{shelf(" < Walker")}", "Shelf.new"],
  "the app opens the library's class" => ["class Visitor; #{SEND}; end\nclass Shelf < Visitor; end", shelf, "Shelf.new"],
  "a class of the class" => ["class Visitor < Module; #{SEND}; end", "class Shelf < Visitor\n#{SHELF}end\n", "Shelf.new"],
  "in class << self" => ["class Visitor; class << self; #{SEND}; end; end", "class Class\n#{SHELF}end\n", "Visitor"],
  "a def self" => ["class Visitor; def self.visit(name, a, b) = send(TABLE[name], a, b); end", "class Module\n#{SHELF}end\n", "Visitor"],
  "a def in a def" => ["class Visitor; def start; def visit(name, a, b) = send(TABLE[name], a, b); end; end", shelf(" < Visitor"), "Shelf.new.tap(&:start)"],
  "Struct.new above" => ["class Visitor < Struct.new(:a); #{SEND}; end", shelf(" < Visitor"), "Shelf.new(1)"],
  "Class.new holds the call" => ["Visitor = Class.new { #{SEND} }", shelf(" < Visitor"), "Shelf.new"],
  "a superclass in a string of the app" => ["class Visitor; #{SEND}; end", "eval \"class Shelf < Visitor; end\"\n#{shelf}", "Shelf.new"],
  "Class.new with a superclass in the app" => ["class Visitor; #{SEND}; end", "Shelf = Class.new(Visitor)\n#{shelf}", "Shelf.new"],
  "a superclass by a local" => ["class Visitor; #{SEND}; end", "above = Visitor\n#{shelf(" < above")}", "Shelf.new"],
  "inherited by the app from a library that opens Object" => ["class Object; #{SEND}; end", shelf, "Shelf.new"],
  "DelegateClass" => ["require \"delegate\"\nclass Visitor < DelegateClass(Array); #{SEND}; end", shelf(" < Visitor"), "Shelf.new([])"],
  "a class of the same last name" => ["module Kit; class Shelf; #{SEND}; end; end", shelf(" < Kit::Shelf"), "Shelf.new"],
  "an app's module that is mixed in" => ["class Visitor; #{SEND}; end", "module Shelf\n#{SHELF}end\nVisitor.include(Shelf)\n", "Visitor.new"],
  "an app's nested class" => ["class Visitor; #{SEND}; end", "module Kit\n  class Shelf < Visitor\n#{SHELF}  end\nend\n", "Kit::Shelf.new"],
  "a refinement holds the call" => ["class Visitor; end\nmodule Fine; refine(Visitor) { #{SEND} }; end\nclass Runner; using_off = 1; end", "using Fine\n#{shelf(" < Visitor")}", "Shelf.new"]
}.freeze

loaded = ENV["LOADED"] # whether the process that reads holds the classes
FORMS.each do |name, (library, app, object)|
  Dir.mktmpdir do |dir|
    path = File.join(dir, "library.rb")
    File.write(path, "#{TABLE}#{library}\n")
    File.write(File.join(dir, "app.rb"), app)
    ruby = "#{app.include?("Shelf\n") && library.match?(/< Shelf|PARENT/) ? "#{app}\nload #{path.inspect}" : (name.include?("below") ? "" : "load #{path.inspect}\n#{app}")}\n#{object}.visit(:refused, :first, 2)\np $got\n"
    ruby = "#{app.lines.take_while { !_1.start_with?("class Low") }.join}load #{path.inspect}\n#{app.lines.drop_while { !_1.start_with?("class Low") }.join}#{object}.visit(:refused, :first, 2)\np $got\n" if name.start_with?("below")
    out, = Open3.capture2e(RbConfig.ruby, "-W0", "-e", ruby)
    reaches = out.include?("[:first, 2]")
    asked = Sigfactory::GivenNames.asked([app])
    counts = if asked.empty? then "not asked"
             elsif loaded
               code = "$LOAD_PATH.replace(#{$LOAD_PATH.inspect}); require \"sigfactory/reflect\"; require \"sigfactory/library_calls\"; begin; load #{File.join(dir, "app.rb").inspect}; rescue NameError; end; begin; load #{path.inspect}; load #{File.join(dir, "app.rb").inspect}; rescue NameError; end; print Sigfactory::Reflect.library_calls(#{asked.inspect}, [#{path.inspect}]).values.any?(&:any?)"
               Open3.capture2e(RbConfig.ruby, "-W0", "-e", code).first.lines.last.to_s[0, 60]
             else Sigfactory::Reflect.library_calls(asked, [path]).values.any?(&:any?).to_s
             end
    word = reaches ? (counts == "false" ? "MISS" : "ok") : (counts == "true" ? "held" : "ok")
    puts "#{word}  #{name}: Ruby #{reaches ? "reaches" : "does not reach"}, counted: #{counts}  #{asked.first}#{"  #{out.lines.first.to_s[0, 90].strip}" unless reaches || name.start_with?("control")}"
  end
end
