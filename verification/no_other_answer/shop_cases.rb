# frozen_string_literal: true

# One booted shop per form (ONLY names it). A form gives a note's `one`
# another body, or hands a method an object that claims another class, by a
# way that the reading may take for the boot's or for prose.

NOTE = "class Note\n  def one = 1\n  def said = one\nend\n"
LOUD = "module Loud\n  def one = \"x\"\nend\n"
IGNORE = "Rails.autoloaders.main.ignore(Rails.root.join(\"app/extras\"))\n"
FILE = "require Rails.root.join(\"app/extras/loud\").to_s"
TOLD = ->(made) { { "app/models/told.rb" => "class Told\n  def ask(v)\n    v.is_a?(String) ? v : 1\n  end\n  def go = ask(#{made})\nend\n" } }
HIGH = { "app/models/sheet.rb" => "class Sheet\n  def one = 1\nend\n", "app/models/note.rb" => "class Note < Sheet\n  def said = one\nend\n" }
extra = ->(line, required = FILE) { { "app/models/note.rb" => NOTE, "app/extras/loud.rb" => LOUD + line, "config/initializers/loud.rb" => "#{IGNORE}#{required}\n" } }
block = ->(line, more = "") { { "app/models/note.rb" => NOTE.sub("= one\n", "= (#{more.empty? ? "nil" : more}; one)\n"), "app/models/loud.rb" => LOUD, "config/initializers/loud.rb" => "LATER = []\n#{line}\n" } }
# name => [files, what Ruby gives, the method]
FORMS = {
  "control" => [{ "app/models/note.rb" => NOTE }, "1", "Note#said"],
  "required, nothing mixed in" => [extra.(""), "1", "Note#said"],
  "required in development alone" => [extra.("Rails.application.config.to_prepare { Note.prepend Loud }\n", "#{FILE} if Rails.env.development?"), "1", "Note#said"],
  "required in development alone, a loader's block" => [extra.("Rails.autoloaders.main.on_load(\"Note\") { it.prepend Loud }\n", "#{FILE} if Rails.env.development?"), "1", "Note#said"],
  "required but in tests" => [extra.("Rails.autoloaders.main.on_load(\"Note\") { it.prepend Loud }\n", "#{FILE} unless Rails.env.development?"), "\"x\"", "Note#said"],
  "a block with a condition" => [block.("Rails.autoloaders.main.on_load(\"Note\") { |note| note.prepend Loud unless Rails.env.development? }"), "\"x\"", "Note#said"],
  "a block that keeps the class" => [block.("Rails.autoloaders.main.on_load(\"Note\") { |note| LATER << note }", "LATER.first.prepend(Loud)"), "\"x\"", "Note#said"],
  "a block that keeps a block" => [block.("Rails.autoloaders.main.on_load(\"Note\") { |note| LATER << -> { note.prepend Loud } }", "LATER.first.call"), "\"x\"", "Note#said"],
  "a block that keeps a block, by a helper" => [block.("Rails.autoloaders.main.on_load(\"Note\") { |note| LATER.push(1).each { |_| Thread.new { sleep 0.01; note.prepend Loud } } }"), "\"x\"", "Note#said"],
  "code in pieces" => [TOLD.("eval(\"ActiveSupport::OptionMerger.new(\" + \"'a', {}\" + \")\")"), "Object.new", "Told#ask"],
  "code in a format" => [TOLD.("eval(format(\"ActiveSupport::OptionMerger.new(%s, {})\", \"1\"))"), "Object.new", "Told#ask"],
  "code in one string" => [TOLD.("eval(\"ActiveSupport::OptionMerger.new(1, {})\")"), "Object.new", "Told#ask"],
  "a matcher in a class, control" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nRSpec.describe Note do\n  it { expect([Loud]).to include(Loud) }\nend\n" }, "1", "Note#said"],
  "a matcher in a class" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nObject.include(\n  RSpec::Matchers\n)\nclass Note\n  begin\n    expect(1).to(include(Loud))\n  rescue StandardError\n    nil\n  end\nend\n" }, "\"x\"", "Note#said"],
  "a checked spec opens the class" => [{ **HIGH, "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"spec\"\nend\n", "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nclass Note\n  include Loud\nend\n" }, "\"x\"", "Note#said"],
  "an unchecked test opens the class" => [{ **HIGH, "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/models/loud.rb" => LOUD, "test/models/note_test.rb" => "require \"test_helper\"\nclass Note\n  include Loud\nend\n" }, "\"x\"", "Note#said"],
  "a spec opens the class" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nclass Note\n  include Loud\nend\n" }, "\"x\"", "Note#said"],
  "a test opens the class" => [{ **HIGH, "app/models/loud.rb" => LOUD, "test/models/note_test.rb" => "require \"test_helper\"\nclass Note\n  include Loud\nend\n" }, "\"x\"", "Note#said"],
  "a spec makes a class below" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nRSpec.describe Note do\n  it { expect(Class.new(Note) { include Loud }.new.said).to eq(\"x\") }\nend\n" }, "\"x\"", "Note#said"],
  "a spec writes a class below" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nclass Low < Note\n  include Loud\nend\n" }, "\"x\"", "Note#said"],
  "a spec opens it by class_eval" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nNote.class_eval { include Loud }\n" }, "\"x\"", "Note#said"],
  "a spec writes a class below, with a rescue" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nclass Low < Note\n  begin\n    include Loud\n  rescue StandardError\n    nil\n  end\nend\n" }, "\"x\"", "Note#said"],
  "a matcher in a class, the module by another name" => [{ **HIGH, "app/models/loud.rb" => LOUD, "spec/models/note_spec.rb" => "require \"rails_helper\"\nWORDS = RSpec::Matchers\nObject.include(WORDS)\nclass Note\n  begin\n    expect(1).to(include(Loud))\n  rescue StandardError\n    nil\n  end\nend\n" }, "\"x\"", "Note#said"],
  "a name side by side" => [TOLD.("Object.const_get(\"ActiveSupport::Option\" \"Merger\").new(\"a\", {})"), "Object.new", "Told#ask"],
  "a name in a format" => [TOLD.("Object.const_get(\"ActiveSupport::%sMerger\" % \"Option\").new(\"a\", {})"), "Object.new", "Told#ask"],
  "a name in small letters" => [TOLD.("\"active_support/option_merger\".camelize.constantize.new(\"a\", {})"), "Object.new", "Told#ask"],
  "a name glued" => [TOLD.("Object.const_get(\"ActiveSupport::\#{\"Option\"}Merger\").new(\"a\", {})"), "Object.new", "Told#ask"],
  "pieces for class_eval" => [TOLD.("Told.class_eval(\"ActiveSupport::OptionMerger.new(\" + \"'a', {}\" + \")\")"), "Object.new", "Told#ask"],
  "pieces for ERB" => [TOLD.("(ERB.new(\"<% LATER << ActiveSupport::OptionMerger.new(\" + \"'a', {}) %>\").result(binding); LATER.last)").merge("config/initializers/later.rb" => "LATER = []\n"), "Object.new", "Told#ask"],
  "pieces for a runner of the app" => [TOLD.("Run.new.of(\"ActiveSupport::OptionMerger.new(\" + \"'a', {}\" + \")\")").merge("app/models/run.rb" => "class Run\n  def of(code) = TOPLEVEL_BINDING.eval(code)\nend\n"), "Object.new", "Told#ask"],
  "context of a module function" => [{ "app/models/note.rb" => NOTE, "app/models/loud.rb" => "module Loud\n  module_function\n\n  def context(name) = define_method(name) { \"x\" }\nend\n",
    "spec/models/low_spec.rb" => "require \"rails_helper\"\nclass Low < Note\n  extend Loud\n  context \"one\"\nend\n" }, "\"x\"", "Note#said"],
  "context of a module" => [{ "app/models/note.rb" => NOTE, "app/models/loud.rb" => "module Loud\n  def context(name) = define_method(name) { \"x\" }\nend\n",
    "spec/models/low_spec.rb" => "require \"rails_helper\"\nclass Low < Note\n  extend Loud\n  context \"one\"\nend\n" }, "\"x\"", "Note#said"]
}.freeze
ONLY = ENV.fetch("ONLY")
files, value, target = FORMS.fetch(ONLY)
SHOP = { "write" => files }.freeze
CASES = [["shop: #{ONLY}", nil, value, target]].freeze
