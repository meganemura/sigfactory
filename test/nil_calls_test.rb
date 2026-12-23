# frozen_string_literal: true

require "test_helper"
require "sigfactory/nil_calls"

# Which names raise on nil, whatever the app's texts do to nil's classes.
class NilCallsTest < Minitest::Test
  ITEM = "class Item\n  def label = \"a\"\nend\n"

  # What gives nil the name, or may: each takes it away.
  GIVEN = {
    "a def" => "class NilClass\n  def label = 1\nend\n",
    "a def on Object" => "class Object\n  def label = 1\nend\n",
    "a def on Kernel" => "module Kernel\n  def label = 1\nend\n",
    "a def at the top" => "public def label = 1\n",
    "an alias" => "class NilClass\n  alias label to_a\nend\n",
    "alias_method" => "class NilClass\n  alias_method :label, :to_a\nend\n",
    "a reader" => "class NilClass\n  attr_reader :label\nend\n",
    "Forwardable" => "class NilClass\n  extend Forwardable\n  def_delegator :to_s, :size, :label\nend\n",
    "a refinement" => "module Calm\n  refine(NilClass) { def label = 1 }\nend\n",
    "a refinement of a value" => "module Calm\n  [NilClass].each { |type| refine(type) { def label = 1 } }\nend\n",
    "a def on nil" => "def nil.label = 1\n",
    "a def on a local" => "none = nil\ndef none.label = 1\n",
    "a singleton class" => "none = [nil].first\nclass << none\n  def label = 1\nend\n",
    "define_method" => "[nil.class].each { |type| type.define_method(:label) { 1 } }\n",
    "a string run as code" => "NilClass.class_eval(\"def label = 1\")\n",
    "a constant that names NilClass" => "None = NilClass\nclass None\n  def label = 1\nend\n",
    "a class nobody makes" => "Library::Null.class_eval { def label = 1 }\n",
    "an interpolated name" => "%w[a b].each { |x| NilClass.define_method(\"la\#{x}el\") { 1 } }\n",
    "method_missing" => "class NilClass\n  def method_missing(*) = 1\nend\n",
    "method_missing on Object" => "class Object\n  def method_missing(*) = 1\nend\n",
    "method_missing by define_method" => "NilClass.define_method(:method_missing) { |*| 1 }\n"
  }.freeze

  # What gives another object the name, and nil none.
  APART = {
    "nothing" => "",
    "a def of another class" => "class Other\n  def label = 1\nend\n",
    "a method_missing of a class" => "class Proxy\n  def method_missing(name, *) = name\nend\n",
    "a method of the class NilClass itself" => "class NilClass\n  def self.label = 1\nend\n",
    "a module no code mixes in later" => "module Named\n  def label = 1\nend\n",
    "a prepend of a module" => "module Named\n  def other = 1\nend\nclass Other\n  prepend Named\nend\n",
    "a prepend to a class of a library" => "module Patches\n  module Quiet\n    def other = 1\n  end\n  Library::Page.prepend(Quiet)\nend\n",
    "a refinement of another class" => "module Calm\n  refine(Item) { def other = 1 }\nend\n"
  }.freeze

  def test_a_name_that_nil_may_answer_does_not_raise
    left = GIVEN.select { |_, text| calls(ITEM + text).raises?("label") }

    assert_empty left.keys
  end

  def test_a_name_that_only_another_object_answers_raises
    lost = APART.reject { |_, text| calls(ITEM + text).raises?("label") }

    assert_empty lost.keys
  end

  def test_a_module_that_code_mixes_in_later_gives_nil_its_names
    text = "#{ITEM}module Named\n  def label = 1\nend\n"

    refute_predicate calls(text, mixed: Set["Named"]), :nil?
    refute calls(text, mixed: Set["Named"]).raises?("label")
    refute calls(text, mixed: nil).raises?("label")
    assert calls(text, mixed: Set["Other"]).raises?("label")
  end

  def test_what_the_booted_app_and_the_signatures_say_counts
    refute calls(ITEM, answers: ["label"]).raises?("label")
    refute calls(ITEM, answers: ["method_missing"]).raises?("label")
    refute calls(ITEM, declared: ->(name) { name == "label" }).raises?("label")
    refute calls(ITEM).raises?("+")
    refute calls(ITEM).raises?("[]")
  end

  def test_a_refused_call_counts_only_on_a_union_with_nil
    rows = [["name", "(::Item | nil)"], ["price", "::Item | nil"], ["size", "nil"], ["bare", "::Item"], ["+", "::Integer | nil"], ["one", "::Array[::Item | nil]"]]

    assert_equal %w[name price], Sigfactory::NilCalls.refused(rows.map { |name, type| call(name, type) })
    assert_empty Sigfactory::NilCalls.refused([call("name", "::Item | nil", kind: "typed")])
  end

  def test_the_call_on_nil_alone_holds_its_def
    found = calls("class Shop\n  def show\n    item = nil\n    item.label\n  end\nend\n")
    reasons, lines = found.alone([call("label", "nil", line: 4)], Set["label"])

    assert_equal({ ["app/a.rb", 2] => "it calls `label` on line 4 on a value that the checker takes for nil" }, reasons)
    assert_equal [2, 3, 4, 5], lines.map(&:last).sort
    assert_empty found.alone([call("label", "::Item | nil", line: 4)], Set["label"]).first
    assert_empty found.alone([call("label", "nil", line: 4)], Set.new).first
  end

  def test_the_line_on_nil_is_no_method_that_a_call_reaches
    told = Sigfactory::NilCalls.told([call("label", "::Item | nil", reached: ["::Item#label", "::NilClass#label"]), call("to_s", "nil", reached: ["::NilClass#to_s"])], Set["label"])

    assert_equal [["::Item#label"], ["::NilClass#to_s"]], told.map(&:reached)
  end

  def test_the_signature_parses
    assert_equal "", Sigfactory::NilCalls.signature([])
    _, _, (declaration,) = RBS::Parser.parse_signature(Sigfactory::NilCalls.signature(%w[name= label good?]))

    assert_equal %i[good? label name=], declaration.members.map(&:name)
  end

  private

  def calls(text, answers: [], mixed: Set.new, declared: ->(_) { false })
    texts = { "app/a.rb" => text }
    kinds = Sigfactory::Outline.of(text).to_h { [_1.name, _1.kind] }
    Sigfactory::NilCalls.new(answers, [], Sigfactory::Redefined.definitions(texts), texts, mixed, kinds:, declared:) { nil }
  end

  def call(name, type, kind: "no_method", line: 1, reached: [])
    Sigfactory::Parameters::Call.new(path: "app/a.rb", line:, name:, kind:, receiver: "lvar", receiver_type: type, reached:, arguments: [], keywords: {}, spread: nil)
  end
end
