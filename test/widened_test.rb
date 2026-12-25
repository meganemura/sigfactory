# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/widened"
require "sigfactory/doubts/collection_flow"

# What the checker is told of the collections of a def whose elements are in
# doubt, and which of those defs keep their types.
class WidenedTest < Minitest::Test
  W = Sigfactory::Widened

  def test_a_type_with_nothing_said_of_what_it_holds
    { "::Array[::Integer]" => "::Array[untyped]", "::Hash[::Symbol, ::Array[::String]] | nil" => "::Hash[untyped, untyped] | nil",
      "[ ::Integer, ::String ]" => "::Array[untyped]", "{ a: ::Integer }" => "::Hash[untyped, untyped]", "::Enumerator[::Integer, ::Array[::Integer]]" => "::Enumerator[untyped, untyped]",
      "::Integer" => "::Integer", "::Range[::Integer]" => "::Range[::Integer]", "::Book::Relation" => "::Book::Relation",
      "^(::Integer) -> ::Array[::Integer]" => "^(::Integer) -> ::Array[untyped]", "bool" => "bool" }.each do |text, wide|
      assert_equal wide, W.new.type(text)&.gsub(/\A\((.*)\)\z/, '\1'), text
    end
  end

  def test_an_alias_and_a_text_that_is_no_type_say_nothing
    ["::ids", "::Shop::ids | nil", "::Array[", "::Array[::ids]"].each { assert_nil W.new.type(_1), _1 }
  end

  # The notes and whether the def stands once the checker read them, for a
  # def whose unsafe names are given and whose writes have the given types.
  def read(body, unsafe, types, calls = [], given: {}, constants: Set.new, kept: Set.new, apart: ->(_) { false })
    text = "class Q\n  def go(f)\n#{body.gsub(/^(?=.)/, "    ")}\n  end\nend\n"
    fn = Prism.parse(text).value.breadth_first_search { _1.is_a?(Prism::DefNode) }
    entry = Struct.new(:node, :path).new(fn, "a.rb")
    held = { ["a.rb", 2] => W::Held.new(entry:, unsafe: unsafe.to_set, open: false) }
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes = nodes.grep(Prism::LocalVariableWriteNode).map do |node|
      Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", name: node.name.to_s, line: node.location.start_line, column: node.location.start_character_column, type: types.fetch(node.name))
    end
    widened = W.new(constants:, kept:, apart:)
    turns = Array.new(2) { widened.read(held, { "a.rb" => text }, writes, calls, given, ->(call) { call.name == "<<" }) }
    [widened.lines.fetch("a.rb", {}).values, widened.stands?(["a.rb", 2]), turns]
  end

  def call(line, name, type, gives: nil, reached: ["::Array##{name}"])
    Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "typed", receiver: "lvar", receiver_type: type, reached:, arguments: [], keywords: {}, spread: nil, gives:)
  end

  INTS = { x: "::Array[::Integer]", y: "::Array[::Integer]" }.freeze

  # A note of untyped leaves `x ||= y` untyped, so one that came before y had
  # a type goes once.
  def test_a_note_on_a_local_that_a_write_keeps_goes_once
    text = "def go(f)\n  x = f\n  x ||= two\n  x\nend\n"
    fn = Prism.parse(text).value.statements.body.first
    held = { ["a.rb", 1] => W::Held.new(entry: Struct.new(:node, :path).new(fn, "a.rb"), unsafe: Set["go:x"], open: false) }
    widened = W.new
    said = lambda do |second|
      writes = { 2 => "(::Post | nil)", 3 => second }.map { |line, type| Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", name: "x", line:, column: 2, type:, loose: false) }
      widened.read(held, { "a.rb" => text }, writes, [], { %w[go f] => ["::Post | nil"] }, ->(_) { false })
      widened.lines.fetch("a.rb", {}).values
    end
    refute widened.free(held)
    assert_equal [%w[x untyped]], said.("untyped")
    assert widened.free(held)
    assert_empty widened.lines.fetch("a.rb")
    assert_empty said.("::Post")
    assert_equal [%w[x untyped]], said.("untyped")
    refute widened.free(held), "it came back"
    assert_equal [["x", "(::Array[untyped] | ::Post | nil)"]], said.("(::Post | ::Array[::Integer])").map { |name, type| [name, "(#{type.delete("()").split(" | ").sort_by { |arm| arm == "nil" ? "~" : arm }.join(" | ")})"] }
  end

  def test_every_list_of_the_def_gets_a_note_and_the_next_check_stands
    notes, stands, turns = read("x = [1]\ny = [2]\nx << f\nx", ["go:x"], INTS, [call(5, "<<", "::Array[untyped]")])

    assert_equal [["x", "::Array[untyped]"], ["y", "::Array[untyped]"]], notes
    assert stands
    assert_equal [true, false], turns
  end

  # Two annotations on one line leave the whole file unread. The def with
  # another note does not stand on this one.
  def test_a_line_with_another_note_gets_none_of_these
    lines = { "a.rb" => { 2 => ["x", "::Array[untyped]"], 3 => ["y", "::Array[untyped]"] }, "b.rb" => { 2 => ["x", "::Array[untyped]"] } }

    assert_equal({ "a.rb" => { 3 => ["y", "::Array[untyped]"] }, "b.rb" => lines["b.rb"] }, W.beside(lines, { "a.rb" => { 2 => %w[z untyped] }, "c.rb" => { 2 => %w[x untyped] } }))
    assert_equal lines, W.beside(lines, {})
    refute read("x = [1] # @type var z: untyped\nx << f\nx", ["go:x"], INTS, [call(4, "<<", "::Array[untyped]")])[1]
  end

  def test_a_local_that_some_way_does_not_write_may_be_nil
    assert_equal [["x", "::Array[untyped] | nil"]], read("if f\n  x = [1]\nend\nx", ["go:x"], INTS).first.map { |name, type| [name, type.delete("()")] }
  end

  def test_the_value_of_a_write_that_is_read_holds_the_def
    refute read("(x = [1]).each { x << f }.last", ["go:x"], INTS, [call(3, "<<", "::Array[untyped]"), call(3, "last", "::Array[::Integer]")])[1]
  end

  def test_a_change_of_a_list_whose_elements_are_typed_holds_the_def
    refute read("x = [1]\nx << f\nx", ["go:x"], INTS, [call(4, "<<", "::Array[::Integer]")])[1]
  end

  def test_a_name_that_a_note_does_not_reach_holds_the_def
    refute read("x = [1]\nx, b = f\nx", ["go:x"], INTS)[1]
  end

  def test_a_source_that_the_def_reads_again_holds_it
    refute read("x = f.list\nx << 1\nf.list.last", ["go:x"], INTS)[1]
    refute read("x = [f.list].first\nx << 1\nf.list.last", ["go:x"], INTS)[1]
    assert read("x = f.list\nx << 1\nf.list", ["go:x"], INTS, [call(4, "<<", "::Array[untyped]")])[1]
    assert read("x = f.list\nx << 1\nx", ["go:x"], INTS, [call(4, "<<", "::Array[untyped]")])[1]
  end

  # f.list is changed, and the other value is read with a type.
  def test_a_value_of_a_class_that_holds_no_element_is_no_second_source
    stands = lambda do |gives, **more|
      read("x = f.list\nx << 1\nf.push(f.name)", ["go:x"], INTS, [call(4, "<<", "::Array[untyped]", gives: "::Array[untyped]"), call(5, "name", "::Tag", gives:, reached: ["::Tag#name"])], **more)[1]
    end

    assert stands.call("::String")
    assert stands.call("::String | nil")
    assert stands.call("::Order::ActiveRecord_Relation")
    refute stands.call("::Order::ActiveRecord_Associations_CollectionProxy")
    refute stands.call("::Array[::String]")
    refute stands.call("::Order")
    assert stands.call("::Order", apart: ->(name) { name == "::Order" })
    # An overload that an untyped argument chose says nothing.
    refute stands.call(nil)
  end

  def test_a_constant_that_names_a_class_is_no_second_source
    body = "x = f.list\nx << 1\nf.push(Sizes)"
    calls = [call(4, "<<", "::Array[untyped]", gives: "::Array[untyped]")]

    refute read(body, ["go:x"], INTS, calls)[1]
    assert read(body, ["go:x"], INTS, calls, constants: Set[:Sizes])[1]
  end

  # No code changes the list of such a constant or hands it on, so its typed
  # elements say nothing of the list that the def changes.
  def test_a_constant_whose_list_stays_as_written_is_no_second_source
    body = "x = f.list\nx << 1\nSIZES.include?(1)\nf.push(1)"
    calls = [call(4, "<<", "::Array[untyped]", gives: "::Array[untyped]"), call(5, "include?", "::Array[::Integer]", gives: "bool")]

    refute read(body, ["go:x"], INTS, calls)[1]
    assert read(body, ["go:x"], INTS, calls, kept: Set[:SIZES])[1]
  end

  # The literal's own type has the elements' type, so what is asked of the
  # literal is asked of the list in it.
  def test_a_list_in_a_literal_or_an_argument_goes_by_the_type_it_is_given_with
    stands = lambda do |value, type|
      push = call(4, "push", "untyped").with(arguments: [[value, type]], keywords: { "list" => type })
      read("@list << f\nf.push(#{value})", ["@list"], {}, [call(3, "<<", "::Array[untyped]"), push])[1]
    end

    ["@list", "[@list]", "@list || 1", "list: @list"].each do |value|
      assert stands.call(value, "::Array[untyped]"), value
      refute stands.call(value, "::Array[::Integer]"), value
    end
  end

  def test_the_authors_own_type_of_a_local_holds_the_def
    refute read("# @type var x: ::Array[::Integer]\nx = [1]\nx << f\nx", ["go:x"], INTS)[1]
  end
  # A model's queries bear its name, and their blocks only test, as those of
  # Active Record's own classes do. A method of the model is any method.
  def test_whose_block_only_tests
    %w[::Array#select ::ActiveRecord::Relation#select ::Shop::Order::ActiveRecord_Relation#select ::Order::ActiveRecord_AssociationRelation#any?
       ::Order::ActiveRecord_Associations_CollectionProxy#find].each { assert_match Sigfactory::Widened::TESTED, _1 }
    %w[::Order#select ::Order.select ::Order::Relation#select ::Order::ActiveRecord_Relation::Mine#select].each { refute_match Sigfactory::Widened::TESTED, _1 }
  end
end
