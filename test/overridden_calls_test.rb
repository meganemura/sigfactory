# frozen_string_literal: true

require "test_helper"
require "sigfactory/overridden_calls"

# Which class each call's object may be of, and so which bodies are asked
# for. The answer about a class is the caller's: here a table of the classes
# whose objects answer the name with a body of their own. The probes of
# test/probes/unsaid-names run the whole.
class OverriddenCallsTest < Minitest::Test
  SOURCE = <<~RUBY
    class Box
      def label = to_s
      def self.tag = to_s
      def all(rows) = rows.map(&:to_s)
      def own = title
      TOTAL = to_s
    end
  RUBY

  def call(name, line, reached, receiver: nil, type: nil, kind: "typed")
    Sigfactory::Parameters::Call.new(path: "box.rb", line:, name:, kind:, receiver:, receiver_type: type, reached:, arguments: [], keywords: {}, spread: nil)
  end

  def row(name, line, singleton: false)
    Sigfactory::Results::Result.new(path: "box.rb", line:, owner: "::Box", name:, singleton:, body: "::String", body_text: nil, returns: [], input: nil)
  end

  # The names and places found, where the objects of first answer the name.
  def found(call, first:, decided: Set.new)
    asked = []
    answer = lambda do |owner, singleton, name, seen, any|
      asked << [owner, singleton, name, seen, any]
      "#{owner}##{name} below" if first == [owner, singleton]
    end
    rows = [row("label", 2), row("tag", 3, singleton: true), row("all", 4), row("own", 5)]
    [Sigfactory::OverriddenCalls.new({ "box.rb" => SOURCE }, decided, answer).found(rows, [call]), asked]
  end

  def test_a_call_on_self_asks_for_the_owner_of_the_def
    assert_equal [[["box.rb", 2, "to_s", "Box#to_s below"]], [["Box", false, "to_s", Set[["Kernel", false]], false]]], found(call("to_s", 2, ["::Kernel#to_s"]), first: ["Box", false])
    assert_equal [["Box", true]], found(call("to_s", 3, ["::Module#to_s"]), first: nil).last.map { _1.take(2) }
    # In the body of a class a block may run on the class or on an object.
    assert_equal [["Box", false], ["Box", true]], found(call("to_s", 6, ["::Module#to_s"]), first: nil).last.map { _1.take(2) }
  end

  def test_call_owners_across_line_blocks_and_tied_spans
    source = "class Box\n" + "\n" * 60 + <<~RUBY
      def self.tag
        title
        title
      end
      class Inner; def label = title; end
      title
    end
    RUBY
    asked = []
    answer = lambda { |owner, singleton, *| asked << [owner, singleton]; nil }
    query = Sigfactory::OverriddenCalls.new({ "box.rb" => source }, Set.new, answer)
    rows = [row("tag", 62, singleton: true), row("label", 66)]
    [64, 63, 66, 67].each do |line|
      asked.clear
      query.found(rows, [call("title", line, ["::Kernel#title"])])
      expected = case line
                 when 63, 64 then [["Box", true]]
                 when 66 then [["Box::Inner", false], ["Box::Inner", true]]
                 else [["Box", false], ["Box", true]]
                 end
      assert_equal expected, asked, "line #{line}"
    end
  end

  # An error's message is what its to_s says, which the class itself may define.
  def test_the_message_of_an_error_asks_for_its_to_s
    asked = lambda do |reached|
      seen = []
      calls = Sigfactory::OverriddenCalls.new({ "box.rb" => SOURCE }, Set.new, ->(*) {}, written: ->(owner, name) { seen << [owner, name] && "Broken#to_s" })
      [calls.found([], [call("message", 4, [reached], receiver: "local", type: "::Broken")]), seen]
    end
    assert_equal [[["box.rb", 4, "message", "Broken#to_s"]], [["Broken", "to_s"]]], asked.("::Exception#message")
    assert_equal [[], []], asked.("::Letter#message")
  end

  # The checkers type `self.class` in a module as the module's own object, and
  # Ruby gives the class of the object that holds it. A constant is no such value.
  def test_the_class_of_self_asks_for_the_classes_that_may_hold_the_module
    asked = lambda do |receiver, passed: nil|
      seen = []
      each = passed || call("name", 2, ["::Module#name"], receiver:, type: "singleton(::Shown)")
      calls = Sigfactory::OverriddenCalls.new({ "box.rb" => SOURCE }, Set.new, ->(*) {}, hosted: ->(owner, name, _) { seen << [owner, name] && "Box.name" })
      [calls.found([], [each]), seen]
    end
    assert_equal [[["box.rb", 2, "name", "Box.name"]], [["Shown", "name"]]], asked.("send")
    ["const", "self", nil].each { assert_equal [[], []], asked.(_1), _1.inspect }
    # `[self.class].map(&:to_s)`
    listed = call("map", 4, ["::Array#map"], receiver: "array", type: "::Array[singleton(::Shown)]")
    assert_includes asked.("array", passed: listed).last, ["Shown", "to_s"]
  end

  # RSpec runs the block of a group on the group's class, and an example's on
  # an instance of it.
  def test_a_call_on_self_in_an_example_group_asks_for_the_class_of_the_group
    text = "RSpec.describe Box do\n  it { size }\n  context \"in\" do\n    it { size }\n  end\n  it { size }\nend\nsize\n"
    outer, inner = [1, 3].map { Sigfactory::Specs.name("spec/box_spec.rb", _1) }
    asked = lambda do |line, groups|
      seen = []
      call = Sigfactory::Parameters::Call.new(path: "spec/box_spec.rb", line:, name: "size", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Kit#size"], arguments: [], keywords: {}, spread: nil)
      Sigfactory::OverriddenCalls.new({ "spec/box_spec.rb" => text }, Set.new, ->(owner, *) { seen << owner && nil }, groups:).found([], [call])
      seen.uniq
    end
    both = Set[outer, inner]
    assert_equal [[outer], [inner], [outer], ["Object"]], [2, 4, 6, 8].map { asked.(_1, both) }
    assert_equal [["Object"], ["Object"]], [asked.(1, both), asked.(2, Set.new)]
  end

  def test_a_receivers_type_names_the_classes_that_are_asked_for
    {
      "::Order" => [["Order", false]], "(::Order | nil | ::Shop::Till)" => [["Order", false], ["Shop::Till", false]], "singleton(::Order)" => [["Order", true]],
      "::Array[::Order]" => [["Array", false]], "(::Box & self)" => [["Box", false]], "^(::Order) -> ::Till" => [], "untyped" => []
    }.each do |type, owners|
      assert_equal owners, found(call("to_s", 2, ["::Object#to_s"], receiver: "lvar", type:), first: nil).last.map { _1.take(2) }, type
    end
  end

  # An interface says nothing of the class, unless a class stands beside it.
  def test_an_object_that_an_interface_alone_types_may_be_of_any_class
    { "::Order" => [false], "::Order::_Record" => [true], "(::Order | ::Box::_Record)" => [false, true], "(::Order & ::Order::_Record)" => [false],
      "(::Box::_Record & ::_ToS)" => [true], "singleton(::Order)" => [false], "::Order::row" => [true] }.each do |type, any|
      assert_equal any, found(call("to_s", 2, ["::Object#to_s"], receiver: "lvar", type:), first: nil).last.map(&:last), type
    end
    assert_equal [true], found(call("map", 4, ["::Array#map"], receiver: "lvar", type: "::Array[::Order]"), first: nil).last.select { _1[2] == "to_s" && _1[0] == "Order" }.map(&:last)
  end

  # What a block argument calls runs on what the list holds.
  def test_a_name_passed_as_a_block_is_called_on_what_the_receiver_holds
    list = call("map", 4, ["::Array#map"], receiver: "lvar", type: "::Array[::Shop::Till]")
    assert_equal [["box.rb", 4, "to_s", "Shop::Till#to_s below"]], found(list, first: ["Shop::Till", false]).first
    records = call("map", 4, ["::Enumerable#map"], receiver: "lvar", type: "::Order::ActiveRecord_Relation")
    assert_equal [["box.rb", 4, "to_s", "Order#to_s below"]], found(records, first: ["Order", false]).first
  end

  # `each` gives the list back, whatever the method behind it gives.
  def test_a_name_passed_to_a_call_that_gives_its_receiver_back_changes_no_type
    asks = lambda do |name, reached, type, first|
      answer = ->(owner, singleton, asked, *) { "#{owner}##{asked} below" if [owner, singleton, asked] == [*first, "save"] }
      text = "class Box\n  def all(rows) = rows.#{name}(&:save)\nend\n"
      Sigfactory::OverriddenCalls.new({ "box.rb" => text }, Set.new, answer).found([], [call(name, 2, [reached], receiver: "lvar", type:)]).size
    end
    { ["each", "::Array#each", "::Array[::Till]"] => 0, ["tap", "::Kernel#tap", "::Till"] => 0, ["each_value", "::Hash#each_value", "::Hash[::Symbol, ::Till]"] => 0,
      ["map", "::Array#map", "::Array[::Till]"] => 1, ["each", "::Till#each", "::Till"] => 1, ["tap", "::Kernel#tap", "::Array[::Till]"] => 1,
      ["each", "::Array#each", "::Array[::Array[::Till]]"] => 1, ["each", "::Array#each", "::Array[(::Till | untyped)]"] => 1 }.each do |(name, reached, type), count|
      assert_equal count, asks.(name, reached, type, ["Till", false]), "#{type} #{name}"
    end
  end

  # ReplacedCalls asks for the names whose every call on the line keeps its
  # receiver, since it sees where the name is written and not who takes it.
  def test_a_name_is_kept_where_every_call_that_takes_it_gives_its_receiver_back
    first = ->(*) {}
    each = call("each", 2, ["::Array#each"], receiver: "lvar", type: "::Array[::Till]")
    map = call("map", 2, ["::Array#map"], receiver: "lvar", type: "::Array[::Till]")
    { "rows.each(&:save)" => [[each], 1], "rows.each(&:save); more.map(&:save)" => [[each, map], 0], "rows.each(&:save); more.each(&:save)" => [[each], 0],
      "rows.each(&:save); more.map(&:name)" => [[each, map], 1], "rows.each(\n&:save)" => [[each], 1] }.each do |body, (calls, count)|
      kept = Sigfactory::OverriddenCalls.new({ "box.rb" => "def all(rows, more)\n  #{body}\nend\n" }, Set.new, first).kept(calls)
      assert_equal count, kept.size, body
    end
  end

  # sigfactory writes the `tap` of a record that may not be saved, and the
  # app may have written one of its own.
  def test_the_tap_of_an_unsaved_record_is_rubys_where_no_text_defines_one
    answer = ->(_, _, asked, *) { "#{asked} below" if asked == "save" }
    row = call("tap", 2, ["::Till::_Unsaved#tap"], receiver: "lvar", type: "(::Till & ::Till::_Unsaved)")
    ["# another tap below\n", "class Till\n  def tap = yield(1)\nend\n", "Till.define_method(:tap) { 1 }\n", "%i[go tap].each { |name| Till.define_method(name) { 1 } }\n"].zip([0, 1, 1, 1]) do |more, count|
      texts = { "box.rb" => "class Box\n  def all(till) = till.tap(&:save)\nend\n", "till.rb" => more }
      assert_equal count, Sigfactory::OverriddenCalls.new(texts, Set.new, answer).found([], [row]).size, more
    end
  end

  def test_a_call_that_a_family_decides_or_that_claims_nothing_is_left
    title = call("title", 5, ["::Box#title"])
    assert_empty found(title, first: ["Box", false], decided: Set["::Box#title"]).first
    refute_empty found(title, first: ["Box", false]).first
    # An interface of a model's own names the model's method.
    record = call("title", 5, ["::Box::_Record#title"])
    assert_empty found(record, first: ["Box", false], decided: Set["::Box#title"]).first
    # A view's interface gives untyped for each of its methods.
    assert_empty found(call("title", 5, ["::Box::_View#title"]), first: ["Box", false]).first
    assert_empty found(call("title", 5, [], kind: "untyped"), first: ["Box", false]).first
  end
end
