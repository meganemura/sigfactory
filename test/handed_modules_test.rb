# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/handed_modules"

class HandedModulesTest < Minitest::Test
  LIBRARY = %w[Array File Kernel Object ActiveRecord::Base].freeze
  LOUD = "module Loud\n  def count = 7\nend\n"

  def read(source, texts = { "a.rb" => source })
    spaces = texts.each_value.flat_map { Sigfactory::Outline.of(_1) }
    boot = Sigfactory::ClosedWorld.boot(texts, {}, Sigfactory::Redefined.definitions(texts))
    Sigfactory::HandedModules.new(texts, spaces, ->(name) { LIBRARY.include?(name) }, boot)
  end

  def test_the_body_of_an_own_class_or_module_puts_a_module_there_alone
    ["class Till\n  include Loud\nend", "class Till\n  self.prepend(Loud)\nend", "class Till\n  extend Loud if ENV[\"LOUD\"]\nend", "class Till\n  class << self\n    include Loud\n  end\nend",
     "module Quiet\n  include Loud\nend", "module Quiet\n  extend self\nend", "Till = 1\nclass Shop::Till\n  send(:include, Loud)\nend",
     "class Till\nend\nTill.prepend(Loud)", "class Till\nend\nTill.include(Loud) unless ENV[\"LOUD\"]"].each do |code|
      assert_equal Set.new, read("#{LOUD}#{code}\n").names, code
    end
  end

  def test_every_other_place_may_put_it_on_any_object
    ["Array.prepend(Loud)", "class Array\n  include Loud\nend", "class ActiveRecord::Base\n  extend Loud\nend", "def f(x) = x.extend(Loud)", "class Till\n  def f = extend(Loud)\nend", "class Till\n  def self.f(x) = x.include(Loud)\nend",
     "class Till\n  class << File\n    include Loud\n  end\nend", "class Till\n  File.singleton_class.include(Loud)\nend", "class Till\n  register { include Loud }\nend", "extend Loud", "Loud.send(:prepend_features, Array)", "Loud.append_features(Array)",
     "Array.send(:include, Loud)", "Array.public_send(\"prepend\", Loud)", "Array.class_eval \"include Loud\"", "refine(Array) { import_methods Loud }", "posts.extending(Loud)", "class Post\n  has_many :lines, extend: Loud\nend",
     "class Post\n  has_many :lines, extend: [Loud]\nend", "helper Loud", "register(mods: { a: [Loud] })", "register(quiet ? 1 : Loud)", "class File\n  class Till\n  end\nend\nmodule Shop\n  class File\n  end\nend\nFile.prepend(Loud)",
     "Top = Array\nclass Top\n  include Loud\nend", "class Till\nend\nTill = Array\nTill.prepend(Loud)", "class Till\n  [1].select { include Loud }\nend"].each do |code|
      found = read("#{LOUD}#{code}\n").names
      assert found.nil? || found.include?("Loud"), code
    end
  end

  def test_a_value_that_the_text_does_not_settle_may_be_any_module
    ["Array.prepend(pick)", "def f(x) = Array.prepend(x)", "Array.include(*MODS)", "[Loud].each { Array.prepend(_1) }", "x = Loud\nArray.prepend(x)", "Array.method(:prepend)", 
     "Other = Loud\nArray.prepend(Other)", "Odd = Module.new { def count = 7 }\nArray.prepend(Odd)", "def f(x) = posts.extending(x)", "has_many :lines, extend: pick", "m = Module.new { def count = 7 }\nm = Loud\nArray.prepend(m)",
     "Array.include(Rails.application.helpers)"].each do |code|
      assert_nil read("#{LOUD}#{code}\n").names, code
    end
  end

  # The defs of such a module count for the bodies that they stand in.
  # RSpec's `include` asks what a value holds.
  def test_an_expectation_mixes_nothing_in
    names = ->(code, path = "spec/box_spec.rb", other = "") { read(nil, { "lib/loud.rb" => LOUD, path => code, "lib/other.rb" => other }).names }
    held = "expect(page).to include(card.title)"
    [held, "expect(page).not_to include card.title, Loud", "is_expected.to include(card.title)", "expect(page).to have_attributes(body: include(card.title))", "expect { go }.to change { page }.to(include(card.title))",
     "expect(page).to include(\"a\").and include(card.title)"].each { |code| assert_equal Set.new, names.("it(\"has\") { #{code} }"), code }
    # What runs apart from the expectation, or where another code answers.
    ["include(card.title)", "let(:it_has) { include(card.title) }", "expect(page).to satisfy { include(card.title) }", "wait(page).to include(card.title)",
     "expect(page).to Array.include(card.title)", "page.expect.to include(card.title)"].each { |code| assert_nil names.("it(\"has\") { #{code} }"), code }
    assert_nil names.("it(\"has\") { #{held} }", "lib/box.rb")
    assert_nil names.("it(\"has\") { #{held} }", "spec/box_spec.rb", "def expect(page) = page")
    assert_nil names.("it(\"has\") { #{held} }", "spec/box_spec.rb", "Object.include RSpec::Matchers")
  end

  def test_a_module_with_no_name_hands_on_the_bodies_around_it
    assert_equal Set["Shop"], read("module Shop\n  Array.prepend(Module.new { def count = 7 })\nend\n").names
    assert_equal Set["Shop"], read("module Shop\n  odd = Module.new { def count = 7 }\n  Array.prepend(odd)\nend\n").names
    assert_equal Set["Search"], read("class Search\n  def self.[](name) = Module.new { define_method(name) { 7 } }\nend\nArray.include(Search[:count])\n").names
    assert_equal Set["Loud"], read("#{LOUD}Array.prepend(Module.new { include Loud })\n").names
    assert_equal Set.new, read("File.include(Rails.application.routes.url_helpers)\n").names
  end

  # The texts do not show what the code that gets the value does with it.
  def test_a_module_that_stands_as_a_value_may_be_any_object_s
    ["mods = [Loud]\nregister(mods)", "MODS = { a: Loud }", "def pick = Loud", "@loud = Loud", "Loud.tap { |each| register(each) }", "Loud.freeze.then { register(_1) }", "register(\"Loud\")", "register(:Loud)", "register(\"Shop::Loud\")", "register(*[Loud])",
     "module Loud\n  register(self)\nend", "module Loud\n  def self.put = register(self)\nend", "module Loud\n  class << self\n    def put = register(self)\n  end\nend", "module Loud\n  extend self\n  def put = register(self)\nend",
     "module Loud\n  module_function\n  def put = register(self)\nend", "module Loud\n  def self.included(base) = base.extend(self)\nend", "Loud.module_eval { register(self) }", "x ||= Loud", "include Loud", "x = y ? Loud : nil", "[1].each { return Loud }"].each do |code|
      assert_equal Set["Loud"], read("#{LOUD}#{code}\n").names, code
    end
  end

  # What a module mixes in lands where the module does.
  def test_a_module_brings_the_ones_it_holds
    ["module Outer\n  include Loud\nend", "module Outer\nend\nOuter.include(Loud)", "module Outer\n  included do\n    include Loud\n  end\nend", "module Outer\n  prepend Loud if ENV[\"LOUD\"]\nend",
     "module Outer\n  def self.put = include(Loud)\nend"].each do |code|
      assert_equal Set["Outer", "Loud"], read("#{LOUD}#{code}\nArray.prepend(Outer)\n").names, code
      assert_equal Set.new, read("#{LOUD}#{code}\n").names, code
    end
    assert_nil read("module Outer\n  include pick\nend\nArray.prepend(Outer)\n").names
  end

  def test_a_call_that_asks_about_a_module_hands_it_on_to_nothing
    ["x.is_a?(Loud)", "Loud === x", "x <= Loud", "case x\nwhen Loud then 1\nend", "RSpec.describe Loud do\nend", "File.ancestors.include?(Loud)", "Loud.count", "register(Loud::Bell)", "raise Loud::Error", "x in Loud", "defined?(Loud)",
     "begin\nrescue Loud\nend", "module Loud\n  def me = [self]\nend", "module Loud\n  extend self\nend", "autoload :Loud, \"loud\"", "Loud.new.count(\"loud one\", \"\\xff\")"].each do |code|
      assert_equal Set.new, read("#{LOUD}#{code}\n").names, code
    end
  end

  # What a text mixes in where no static mixin says so takes the types of
  # the variables that the module writes. An expectation mixes nothing in.
  def test_an_expectation_of_a_spec_mixes_in_no_module
    kept = "expect(shelf.names).to include(shelf.first)"
    mixed = lambda do |line, path = "spec/shelf_spec.rb"|
      files = { path => "describe Shelf do\n  it(\"has a name\") { #{line} }\nend\n" }
      known = Sigfactory::Workspace.new(".").send(:shown_mixers, files, Shop.facts)
      Sigfactory::Outline.dynamic_mixins(files.fetch(path), known: known.fetch(path)).map(&:first)
    end
    assert_empty mixed.(kept)
    assert_equal [nil], mixed.("include(shelf.first)")
    assert_equal [nil], mixed.("expect(shelf).to satisfy { include(shelf.first) }")
    assert_equal [nil], mixed.(kept, "app/models/shelf.rb")
    assert_equal [nil], mixed.("#{kept} }\n  def expect(any) = any.tap {")
    # The tags of an RSpec configuration and a text are no modules.
    assert_equal ["Pages"], mixed.("config.include Pages, type: :feature")
    assert_empty mixed.("path.prepend(\"/\")")
    assert_equal [nil], mixed.("path.prepend(slash)")
    assert_equal [nil], mixed.("config.include pages, type: :feature")
  end
end
