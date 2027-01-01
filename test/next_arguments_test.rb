# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/next_arguments"

class NextArgumentsTest < Minitest::Test
  def sites(body)
    Sigfactory::NextArguments.of("q.rb" => "def go\n#{body}\nend")
  end

  def test_only_the_next_call_with_no_other_evaluation_counts
    assert_equal({ ["q.rb", 3, "take"] => [2, "@item", "go"] }, sites("@item = make\ntake @item"))
    ["other.take @item", "take @item, reset", "take(reset, @item)", "take @other",
     "reset; take @item", "take @item; take @item", "take(@item) { reset }", "take @item if reset",
     "take(*@item)", "take @item.to_s"].each do |use|
      assert_empty sites("@item = make\n#{use}"), use
    end
    assert_empty sites("@item = make; take @item")
    assert_empty sites("@item ||= make\ntake @item")
  end

  def test_the_round_must_trust_the_write_and_the_argument
    places = sites("@item = make\ntake @item")
    call = Sigfactory::Parameters::Call.new(path: "q.rb", line: 3, name: "take", kind: "typed", receiver: nil, receiver_type: "self",
                                            reached: ["::Q#take"], arguments: [["ivar", "untyped"]], keywords: {}, spread: nil)
    write = Sigfactory::Results::Assignment.new(path: "q.rb", line: 2, name: "@item", type: "::Item", owner: "::Q", within: "go", singleton: false)
    given = lambda do |rows, held = Set.new, send = call|
      Sigfactory::NextArguments.apply([send], places, rows, held).first.arguments.first.last
    end
    assert_equal "::Item", given.call([write])
    assert_equal "(::Item & ::Item::_Unsaved)", given.call([write.with(type: "(::Item & ::Item::_Unsaved)")])
    [[], [write, write], [write.with(type: "::Item | nil")], [write.with(type: "::Array[::Item]")],
     [write.with(type: "(::Item & ::Other::_Unsaved)")], [write.with(singleton: true)], [write.with(built: true)],
     [write.with(within: "other")]].each { |rows| assert_equal "untyped", given.call(rows) }
    [2, 3].each { |line| assert_equal "untyped", given.call([write], Set[["q.rb", line]]) }
    assert_equal "::Other", given.call([write], Set.new, call.with(arguments: [["ivar", "::Other"]]))
  end
end
