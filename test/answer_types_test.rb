# frozen_string_literal: true

require "test_helper"
require "sigfactory/answer_types"

# What a call by a common name gives whoever answers it, from the bodies of
# the libraries and the texts of the app.
class AnswerTypesTest < Minitest::Test
  Answers = Sigfactory::UntypedAnswers
  Types = Sigfactory::AnswerTypes
  Names = Sigfactory::KnownNames

  def row(name, owner, gives: Answers::OTHER, tops: [Answers.top(owner)], bare: []) = Answers::Row.new(name:, owner:, gives:, place: "a.rb:1", tops:, bare:)

  def types(text, *rows, apart: []) = Types.of(rows, text.is_a?(Hash) ? text : { "app/models/box.rb" => text }, apart).first

  def gives(text) = Answers.open(text).to_h { [_1.name, _1.gives] }

  def test_a_name_has_its_type_where_no_body_gives_another_value
    given = types("class Box\n  def full? = size.present?\nend")
    assert_equal Answers::GIVES, given
  end

  # Each end is a literal of the type, a call by a name of the list, or a
  # call of super, which another body of the name answers.
  def test_a_body_that_shows_the_type_takes_nothing_away
    ["def present? = true", "def empty? = items.empty?", "def ==(other) = other.is_a?(Box) && size == other.size", "def to_s = \"box \#{size}\"", "def to_s = name.to_s",
     "def any?\n  return false if none?\n  super\nend", "def include?(item) = raise(NotImplementedError)", "def to_i = 3"].each { |text| assert_empty gives("class Box\n  #{text}\nend"), text }
  end

  def test_a_body_that_may_give_another_value_takes_the_type_of_its_name_away
    { "def present? = :yes" => "present?", "def empty? = @items" => "empty?", "def ==(other) = size <=> other" => "==", "def to_s = name" => "to_s", "def any? = items.find { _1 }" => "any?",
      "attr_reader :to_s" => "to_s", "alias present? size" => "present?", "alias_method :blank?, :size" => "blank?", "define_method(:zero?) { size }" => "zero?", "Pair = Struct.new(:to_i)" => "to_i" }.each do |text, name|
      given = types("class Box\n  #{text}\nend")
      refute_includes given, name, text
      assert_includes given, "nil?", text
    end
  end

  def test_a_body_that_may_give_nil_makes_the_name_one_that_may
    assert_equal "bool?", types("class Box\n  def full? = 1\n  def include?(item)\n    true if item\n  end\nend")["include?"]
    refute_includes types("class Box\n  def to_s\n    \"box\" if @open\n  end\nend"), "to_s"
  end

  # method_missing answers what every object has only where the object has
  # few methods of its own.
  def test_a_method_missing_answers_the_names_that_not_every_object_has
    given = types("class Box\n  def method_missing(name) = @values[name]\nend")
    assert_includes given, "present?"
    refute_includes given, "empty?"
    # What it hands on under the same name, another body of the name answers.
    assert_includes types("class Box\n  def method_missing(name, ...) = @inner.public_send(name, ...)\nend"), "empty?"
    given = types("class Box < BasicObject\n  def method_missing(name, ...) = @inner.fetch(name)\nend")
    refute_includes given, "present?"
  end

  def test_an_app_that_writes_raise_again_has_no_types
    assert_empty types("class Box\n  def raise(*) = nil\nend")
    refute_empty types("class Box\n  def open = raise(\"shut\")\nend")
  end

  def test_a_body_of_ruby_or_rails_counts_in_every_app_and_another_one_where_the_app_names_its_library
    refute_includes types("", row(">", "Module")), ">"
    refute_includes types("", row("empty?", "ActiveSupport::Box")), "empty?"
    assert_includes types("", row("==", "Vips::Image")), "=="
    refute_includes types("image = Vips::Image.new_from_file(path)", row("==", "Vips::Image")), "=="
    refute_includes types("Vips.open(path) { |image| keep(image) }", row("==", "Vips::Image")), "=="
    # Nothing of the library goes on from a statement that sets it up.
    assert_includes types("Vips.cache_max = 0\nputs 1", row("==", "Vips::Image")), "=="
    assert_includes types("begin\n  1\nrescue Vips::Error\n  2\nend", row("==", "Vips::Image")), "=="
  end

  # An object that a class of the app gives runs the body of a module of a
  # library that the class holds.
  def test_a_body_counts_where_the_app_names_a_class_that_holds_it
    refute_includes types("class SearchParser < Parslet::Parser\nend", row("present?", "Parslet::DSL", tops: %w[Parslet SearchParser])), "present?"
  end

  def test_a_body_that_is_apart_or_of_a_tool_counts_where_the_app_names_its_class
    apart = row("match?", "Temple::Rule", gives: Answers::APART)
    assert_includes types("Temple::Engine.new", apart), "match?"
    refute_includes types("rule = Temple::Rule.new", apart), "match?"
    tool = row("to_s", "Bundler::Settings")
    assert_includes types("root = Bundler.root", tool), "to_s"
    refute_includes types("settings = Bundler::Settings.new(root)", tool), "to_s"
  end

  # Without the premise, every body counts.
  def test_a_withdrawn_premise_lets_every_body_count
    rows = [row("==", "Vips::Image"), row("match?", "Temple::Rule", gives: Answers::APART)]
    assert_equal Answers::GIVES, Types.of(rows, {}).first
    assert_equal Answers::GIVES.except("==", "match?"), Types.of(rows, {}, every: true).first
  end

  def test_a_library_that_only_the_tests_name_counts_where_they_have_types
    texts = { "app/models/box.rb" => "class Box\nend", "test/box_test.rb" => "image = Vips::Image.black(1, 1)" }
    refute_includes types(texts, row("==", "Vips::Image")), "=="
    assert_includes types(texts, row("==", "Vips::Image"), apart: ["test/box_test.rb"]), "=="
    # What a test defines may stand in an object of the app's own classes.
    refute_includes types({ "test/box_test.rb" => "class Box\n  def present? = :yes\nend" }, apart: ["test/box_test.rb"]), "present?"
  end

  def test_a_name_that_code_computes_may_be_any
    refute_includes types("class Box\n  def self.flag(name) = define_method(\"\#{name}?\") { @flags[name] }\n  send(:flag, ARGV.first)\nend"), "present?"
    refute_includes types("class Box\n  attr_reader(*names)\nend"), "to_s"
    assert_includes types("class Box\n  def self.flag(name) = define_method(\"open_\#{name}\") { 1 }\nend"), "present?"
  end

  def test_a_name_that_the_texts_settle_is_that_name
    assert_includes types("class Box\n  NAMES = %i[title url].freeze\n  attr_accessor(*NAMES)\nend"), "to_s"
    refute_includes types("class Box\n  NAMES = %i[title to_s].freeze\n  attr_accessor(*NAMES)\nend"), "to_s"
    macro = "module Marks\n  def marks(name)\n    class_eval <<~CODE\n      def \#{name}? = @\#{name}\n    CODE\n  end\nend\n"
    assert_includes types({ "lib/marks.rb" => macro, "app/models/box.rb" => "class Box\n  extend Marks\n  marks :open\nend" }), "present?"
    refute_includes types({ "lib/marks.rb" => macro, "app/models/box.rb" => "class Box\n  extend Marks\n  marks :present\nend" }), "present?"
  end

  # What the text of a literal says is no name where it is compared, cut, or
  # written out.
  def test_a_text_that_no_code_takes_for_a_name
    ["link.gsub(\"<\", \"&lt;\")", "buffer << \">\".freeze", "buffer.safe_concat((\">\".freeze))", "%(<\#{url}>; rel=next)", "assert_operator count, :<, 2", "assert_predicate box, :present?"].each do |text|
      given = types(text)
      assert_equal Answers::GIVES, given, text
    end
    refute_includes types("mark :present?"), "present?"
  end

  def test_the_names_of_a_constant_that_code_may_change_are_not_settled
    ["NAMES = %i[a]\nNAMES << name\nattr_reader(*NAMES)", "NAMES = %i[a] + other\nattr_reader(*NAMES)", "NAMES = %i[a]\nNAMES = read\nattr_reader(*NAMES)", "NAMES ||= read\nattr_reader(*NAMES)"].each do |text|
      assert_equal({ "a.rb" => text }, Names.written({ "a.rb" => text }), text)
    end
  end

  def test_the_names_of_a_macro_that_something_else_may_call_are_not_settled
    macro = "def self.marks(name) = define_method(name) { 1 }"
    assert_equal "def self.marks(name) = define_method(:\"open\") { 1 }\nmarks :open", Names.written({ "a.rb" => "#{macro}\nmarks :open" })["a.rb"]
    ["marks(*names)", "marks name", "send(:marks, name)", "method(\"marks\")", "alias mark marks", "def self.marks(name) = 1\nmarks :open", "send(\"mark\#{plural}\", name)"].each do |text|
      assert_equal "#{macro}\n#{text}", Names.written({ "a.rb" => "#{macro}\n#{text}" })["a.rb"], text
    end
    changed = "def self.marks(name)\n  name = name.to_s\n  define_method(name) { 1 }\nend\nmarks :open"
    assert_equal changed, Names.written({ "a.rb" => changed })["a.rb"]
  end

  # A review stands for the bodies that were read.
  def test_a_reviewed_body_stands_by_its_text
    text = "module Regexp::Expression\n  module Shared\n    def ==(other) = compare(other)\n  end\nend"
    found = Answers.open(text).fetch(0)
    assert_equal ["Regexp::Expression::Shared", Answers::OTHER], [found.owner, Answers.verdict(found, text)]
  end

  def test_a_method_of_ruby_stands_by_the_method_that_was_called
    assert_nil Answers.native("to_s", "Array", "inspect")
    assert_equal Answers::OTHER, Answers.native("to_s", "Array", "first")
    assert_equal Answers::OTHER, Answers.native("to_s", "Vector", "to_s")
    assert_equal Answers::NIL, Answers.native("<", "Module", "<")
  end
end
