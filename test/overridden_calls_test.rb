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
    answer = lambda do |owner, singleton, name, seen|
      asked << [owner, singleton, name, seen]
      "#{owner}##{name} below" if first == [owner, singleton]
    end
    rows = [row("label", 2), row("tag", 3, singleton: true), row("all", 4), row("own", 5)]
    [Sigfactory::OverriddenCalls.new({ "box.rb" => SOURCE }, decided, answer).found(rows, [call]), asked]
  end

  def test_a_call_on_self_asks_for_the_owner_of_the_def
    assert_equal [[["box.rb", 2, "to_s", "Box#to_s below"]], [["Box", false, "to_s", Set[["Kernel", false]]]]], found(call("to_s", 2, ["::Kernel#to_s"]), first: ["Box", false])
    assert_equal [["Box", true]], found(call("to_s", 3, ["::Module#to_s"]), first: nil).last.map { _1.take(2) }
    # In the body of a class a block may run on the class or on an object.
    assert_equal [["Box", false], ["Box", true]], found(call("to_s", 6, ["::Module#to_s"]), first: nil).last.map { _1.take(2) }
  end

  def test_a_receivers_type_names_the_classes_that_are_asked_for
    {
      "::Order" => [["Order", false]], "(::Order | nil | ::Shop::Till)" => [["Order", false], ["Shop::Till", false]], "singleton(::Order)" => [["Order", true]],
      "::Array[::Order]" => [["Array", false]], "(::Box & self)" => [["Box", false]], "^(::Order) -> ::Till" => [], "untyped" => []
    }.each do |type, owners|
      assert_equal owners, found(call("to_s", 2, ["::Object#to_s"], receiver: "lvar", type:), first: nil).last.map { _1.take(2) }, type
    end
  end

  # What a block argument calls runs on what the list holds.
  def test_a_name_passed_as_a_block_is_called_on_what_the_receiver_holds
    list = call("map", 4, ["::Array#map"], receiver: "lvar", type: "::Array[::Shop::Till]")
    assert_equal [["box.rb", 4, "to_s", "Shop::Till#to_s below"]], found(list, first: ["Shop::Till", false]).first
    records = call("map", 4, ["::Enumerable#map"], receiver: "lvar", type: "::Order::ActiveRecord_Relation")
    assert_equal [["box.rb", 4, "to_s", "Order#to_s below"]], found(records, first: ["Order", false]).first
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
