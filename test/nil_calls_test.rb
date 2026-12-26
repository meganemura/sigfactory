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

  # A def of a test on what its variable holds stands in for the method of
  # whatever it is, and gives nil the name where that is nil.
  def test_a_def_that_a_test_writes_on_an_object
    one = ->(text, path = "test/item_test.rb") { calls(ITEM, others: { path => text }) }
    ["def @item.label = 1\n", "item = Item.new\ndef item.label = 1\n"].each do |text|
      refute one.call(text).raises?("label"), text
      assert one.call(text).raises_or_stands_in?("label"), text
      refute one.call(text, "lib/item_labels.rb").raises_or_stands_in?("label"), text
    end
    assert one.call("").raises_or_stands_in?("label")
    ["def nil.label = 1\n", "class NilClass\n  def label = 1\nend\n", "def @item.label = 1\nclass Object\n  def label = 2\nend\n", "def @item.method_missing(*) = 1\n"].each do |text|
      refute one.call(text).raises_or_stands_in?("label"), text
    end
    GIVEN.each_value { |text| refute calls(ITEM + text).raises_or_stands_in?("label"), text }
  end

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
    assert calls(ITEM).raises?("+")
    assert calls(ITEM).raises?("[]")
    refute calls(ITEM).raises?("[]=")
  end

  def test_a_refused_call_counts_only_on_a_union_with_nil
    rows = [["name", "(::Item | nil)"], ["price", "::Item | nil"], ["size", "nil"], ["bare", "::Item"], ["+", "::Integer | nil"], ["one", "::Array[::Item | nil]"]]

    assert_equal %w[name price +], Sigfactory::NilCalls.refused(rows.map { |name, type| call(name, type) })
    assert_empty Sigfactory::NilCalls.refused([call("name", "::Item | nil", kind: "typed")])
  end

  def test_a_call_on_nil_alone_takes_the_name_away
    found = calls("list.map(&:label)\nlist.select(&:good?)\n")

    assert_equal Set["size"], found.taken([call("size", "nil"), call("name", "::Item | nil"), call("bare", nil), call("price", "::Item")])
    assert_equal Set["size"], found.taken([call("size", "::NilClass")])
    assert_equal Set["label"], found.taken([call("map", "::Array[nil]"), call("select", "::Array[::Item | nil]")])
    assert_equal Set["label"], found.taken([call("map", "::Array[::Item]", arguments: [["nil", "nil"]])])
    assert_empty found.taken([call("map", "::Array[(::Item | nil)] | nil")])
  end

  def test_a_file_that_uses_refinements_from_outside_takes_every_name_it_calls
    call = [call("label", "::Item | nil")]

    assert_equal Set["label"], calls("using Library::Quiet\n").taken(call)
    assert_empty calls("module Calm\n  refine(Item) { def other = 1 }\nend\nusing Calm\n").taken(call)
    assert_empty calls("# using less memory\n").taken(call)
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

  def calls(text, answers: [], mixed: Set.new, others: {}, declared: ->(_) { false })
    texts = { "app/a.rb" => text }.merge(others)
    kinds = Sigfactory::Outline.of(text).to_h { [_1.name, _1.kind] }
    Sigfactory::NilCalls.new(answers, [], Sigfactory::Redefined.definitions(texts), texts, mixed, kinds:, declared:) { nil }
  end

  def call(name, type, kind: "no_method", line: 1, reached: [], arguments: [])
    Sigfactory::Parameters::Call.new(path: "app/a.rb", line:, name:, kind:, receiver: "lvar", receiver_type: type, reached:, arguments:, keywords: {}, spread: nil)
  end

  # Its overload for nil would never be reached, whatever way the signature
  # names the interface.
  def test_an_operator_interface_that_a_signature_asks_for_is_not_let_through
    whole = Sigfactory::NilCalls::OPERATOR_INTERFACES
    assert_equal whole, Sigfactory::NilCalls.unasked(["class A\n  def a: (RBS::Ops::_Addition) -> My_Add\nend\n"])
    assert_equal ["RBS::Ops::_Add"], whole - Sigfactory::NilCalls.unasked(["def a: (RBS::Ops::_Add[untyped, untyped] x) -> void\n"])
    assert_equal ["RBS::Ops::_LessThan", "Comparable::_CompareToZero"].sort, (whole - Sigfactory::NilCalls.unasked(["use RBS::Ops::_LessThan as _Small\n", "type t = ::Comparable::_CompareToZero\n"])).sort
  end
end
