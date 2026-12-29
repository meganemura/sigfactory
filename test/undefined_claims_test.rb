# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/undefined_claims"

# A line of a gem's own signature files whose method the gem no longer
# defines. Each kept case is a way Ruby code gives the method after all, or
# may, so sigfactory says nothing.
class UndefinedClaimsTest < Minitest::Test
  Claims = Sigfactory::FalseSignatures::Claims
  GEMSPEC = "Gem::Specification.new { |spec| spec.name = \"crate\"; spec.version = \"0.1.0\"; spec.summary = \"An invented gem\"; spec.authors = [\"Nobody\"] }\n"
  PLACE = Sigfactory::FalseSignatures::Place.new(path: "sig/crate.rbs", line: 3, column: 2)

  # @rbs body: what class Crate::Shelf holds; outside: the rest of the text
  def undefined(body, outside = "", name: "label", singleton: false, on: "Crate::Shelf", head: "class Shelf", every: [])
    text = "module Crate\n#{head}\n#{body}\nend\nend\n#{outside}\n"
    assert Prism.parse(text).success?, text
    claim = Claims::Method.new(owner: on, name: name, singleton: singleton, visibility: nil, shapes: [], at: PLACE)
    Sigfactory::UndefinedClaims.new({ "lib/crate.rb" => text }) { every.include?(_1) }.of([claim]).map(&:message)
  end

  def test_data_defines_brackets_on_the_record_class
    head = "Shelf = Data.define(:title) do"
    assert_empty undefined("", head:, name: "[]", singleton: true)
    assert_empty undefined("def self.new(title) = self[title.to_s]", head:, name: "[]", singleton: true)
    assert_empty undefined("", head: "Shelf = ::Data.define(:title) do", name: "[]", singleton: true)
    refute_empty undefined("", head:, name: "[]")
    refute_empty undefined("", head:, name: "fetch_title", singleton: true)
    refute_empty undefined("", head: "class Shelf < Data", name: "[]", singleton: true)
    refute_empty undefined("", "module Crate::Data; end", head:, name: "[]", singleton: true)
  end

  def test_a_method_that_no_text_defines_is_said_at_its_claim
    said = ["The signature declares Crate::Shelf#label, but the gem defines no label there"]
    assert_equal said, undefined("def title = 1")
    assert_equal ["The signature declares Crate::Shelf.label, but the gem defines no label there"], undefined("def title = 1", singleton: true)
    # A call of the name, another class's method, and data with a definer's
    # name say nothing of the claim.
    assert_equal said, undefined("def title = label")
    assert_equal said, undefined("def title = 1", "class Other; def label = 1; end")
    assert_equal said, undefined("TABLE = %i[define_method attr_reader].freeze\ndef title(names) = names.map(&:to_s)")
    assert_equal said, undefined("def eval(node) = node\ndef title(node) = eval(node)")
    assert_equal said, undefined("def title = 1", head: "class Shelf < StandardError")
    assert_equal said, undefined("include Comparable\ndef title = 1")
    assert_equal said, undefined("include Named", "module Crate; module Named; def title = 1; end; end")
    assert_equal said, undefined("Spot = Struct.new(:row)\nattr_reader :title")
  end

  def test_a_method_that_the_gem_may_define_is_not_said
    kept = {
      "a def" => ["def label = 1"],
      "a def in a block" => ["def title = 1", "Crate::Shelf.class_eval { def label = 1 }"],
      "a def on an unknown class" => ["def title = 1", "def add(klass) = klass.class_eval { def label = 1 }"],
      "a def in class << self" => ["class << self; def label = 1; end"],
      "a reader" => ["attr_reader :label"],
      "an accessor through a table" => ["%w[label title].each { attr_reader _1 }"],
      "an alias" => ["def title = 1\nalias label title"],
      "a computed define_method" => ["%w[la ti].each { |part| define_method(part + \"bel\") { 1 } }"],
      "a definer that is sent" => ["def self.add(name) = send(:define_method, name) { 1 }"],
      "a definer behind a computed send" => ["HOW = :define_method\ndef self.add(name) = public_send(HOW, name) { 1 }"],
      "a definer as a method object" => ["def self.add(name) = method(:define_method).call(name) { 1 }"],
      "a definer as a block" => ["def self.add(names) = names.each(&:attr_reader)"],
      "a text that runs" => ["def self.add(name) = class_eval(\"def \#{name} = 1\")"],
      "a literal text that runs" => ["class_eval \"def label = 1\""],
      "method_missing" => ["def method_missing(name, *) = 1"],
      "method_missing of a superclass" => ["def title = 1", "class Base; def method_missing(name, *) = 1; end", { head: "class Shelf < ::Base" }],
      "a def of a superclass" => ["def title = 1", "class Base; def label = 1; end", { head: "class Shelf < ::Base" }],
      "a def of a subclass" => ["def title = 1", "class Crate::Box < Crate::Shelf; def label = 1; end"],
      "a def of a module it includes" => ["include Named", "module Crate; module Named; def label = 1; end; end"],
      "a def of a module that is mixed in from outside" => ["def title = 1", "module Named; def label = 1; end\nCrate::Shelf.include(Named)"],
      "a library's module that is mixed in from outside" => ["def title = 1", "Crate::Shelf.include(Library::Named)"],
      "a library's superclass" => ["def title = 1", "", { head: "class Shelf < Library::Base" }],
      "a library's module" => ["include Library::Named"],
      "a superclass that is a call" => ["def title = 1", "", { head: "class Shelf < DelegateClass(Array)" }],
      "OpenStruct" => ["def title = 1", "", { head: "class Shelf < OpenStruct" }],
      "a member of a Struct" => ["def title = 1", "", { head: "Shelf = Struct.new(:label) do" }],
      "a module's instance method" => ["def title = label", "", { head: "module Shelf" }],
      "a class the gem does not define" => ["def title = 1", "", { on: "Library::Shelf" }],
      "a method of Ruby's own superclass" => ["def title = 1", "", { head: "class Shelf < StandardError", name: "full_message" }],
      "a method of every object" => ["def title = 1", "", { name: "inspect" }],
      "a class's own method" => ["def title = 1", "", { name: "new", singleton: true }],
      "a method a library adds to every object" => ["def title = 1", "", { every: ["label"] }]
    }
    said = kept.reject { |_, (body, outside, options)| undefined(body, outside.to_s, **(options || {})).empty? }.keys
    assert_equal [], said
  end

  def test_check_names_the_line_of_a_gem
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "crate.gemspec" => GEMSPEC, "lib/crate.rb" => "module Crate\n  class Shelf\n    def title = 1\n  end\nend\n",
        "test/shelf_test.rb" => "class Crate::Shelf\n  def label = 1\nend\n",
        "sig/crate.rbs" => "module Crate\n  class Shelf\n    def title: () -> Integer\n    def label: () -> Integer\n  end\nend\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      Shop.sigfactory(root, "rbs")
      status, out, = Shop.sigfactory(root, "check")
      assert_includes out, "sig/crate.rbs:4:4: [error] The signature declares Crate::Shelf#label, but the gem defines no label there"
      refute_includes out, "#title"
      assert_equal 1, status

      FileUtils.mkdir_p(File.join(root, "ext"))
      File.write(File.join(root, "ext/crate.c"), "")
      _, out, = Shop.sigfactory(root, "check")
      refute_includes out, "defines no label"
    end
  end
end
