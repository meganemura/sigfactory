# frozen_string_literal: true

require "test_helper"
require "sigfactory/widened"
require "sigfactory/collection_flow"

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
  def read(body, unsafe, types, calls = [], given: {})
    text = "class Q\n  def go(f)\n#{body.gsub(/^(?=.)/, "    ")}\n  end\nend\n"
    fn = Prism.parse(text).value.breadth_first_search { _1.is_a?(Prism::DefNode) }
    entry = Struct.new(:node, :path).new(fn, "a.rb")
    held = { ["a.rb", 2] => W::Held.new(entry:, unsafe: unsafe.to_set, open: false) }
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    writes = nodes.grep(Prism::LocalVariableWriteNode).map do |node|
      Sigfactory::Reassigned::LocalWrite.new(path: "a.rb", name: node.name.to_s, line: node.location.start_line, column: node.location.start_character_column, type: types.fetch(node.name))
    end
    widened = W.new
    turns = Array.new(2) { widened.read(held, { "a.rb" => text }, writes, calls, given, ->(call) { call.name == "<<" }) }
    [widened.lines.fetch("a.rb", {}).values, widened.stands?(["a.rb", 2]), turns]
  end

  def call(line, name, type)
    Sigfactory::Parameters::Call.new(path: "a.rb", line:, name:, kind: "typed", receiver: "lvar", receiver_type: type, reached: ["::Array##{name}"], arguments: [], keywords: {}, spread: nil)
  end

  INTS = { x: "::Array[::Integer]", y: "::Array[::Integer]" }.freeze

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
