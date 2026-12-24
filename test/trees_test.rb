# frozen_string_literal: true

require "test_helper"

# A text is parsed once for all the rules that read it.
class TreesTest < Minitest::Test
  LONG = "class Order\n#{"  def total = 1\n" * 20}end\n"

  def test_a_text_asked_for_again_gives_the_same_tree
    text = LONG.dup
    assert_same Sigfactory::Trees.of(text), Sigfactory::Trees.of(text)
  end

  # A round's texts go when the round is over, and their trees with them.
  def test_the_tree_of_a_dropped_text_goes
    texts = Array.new(20) { "#{LONG}# #{_1}\n" }
    trees = texts.map { Sigfactory::Trees.of(_1) }
    dropped = Array.new(Sigfactory::Trees::SWEPT) { |index| Sigfactory::Trees.of("#{LONG}# dropped #{index}\n".then { |text| index.even? ? text : text.freeze }).object_id }
    GC.start
    others = Array.new(Sigfactory::Trees::SWEPT) { "#{LONG}# other #{_1}\n" }
    others.each { Sigfactory::Trees.of(_1) }
    kept = Sigfactory::Trees.instance_variable_get(:@kept).map { _1.fetch(1).object_id }
    assert_operator (kept & dropped).size, :<, 50
    texts.zip(trees) { |text, tree| assert_same tree, Sigfactory::Trees.of(text) }
  end

  # The rules keep what they know of a node by the node itself, with its file.
  def test_two_files_that_say_the_same_have_two_trees
    refute_same Sigfactory::Trees.of(LONG.dup), Sigfactory::Trees.of(LONG.dup)
  end

  def test_a_text_changed_in_place_is_parsed_again
    text = LONG.dup
    Sigfactory::Trees.of(text)
    text.sub!("Order", "Basket")
    assert_equal :Basket, Sigfactory::Trees.of(text).value.statements.body.first.name
  end

  def test_a_text_that_does_not_parse_says_so_each_time
    text = "#{LONG}class"
    2.times { refute_predicate Sigfactory::Trees.of(text), :success? }
  end
  # The answer goes with the tree, so a changed text is asked again.
  def test_what_is_said_of_a_tree_is_asked_once
    text = LONG.dup
    asked = 0
    names = -> { Sigfactory::Trees.once(Sigfactory::Trees.of(text).value, :name) { asked += 1 } }
    2.times { names.call }
    assert_equal 1, asked
    text.sub!("Order", "Basket")
    names.call
    assert_equal 2, asked
  end

  # A tree that nothing keeps has nowhere to keep an answer.
  def test_a_tree_of_its_own_is_asked_each_time
    tree = Prism.parse(LONG).value
    asked = 0
    2.times { Sigfactory::Trees.once(tree, :name) { asked += 1 } }
    assert_equal 2, asked
  end

  def test_nodes_gives_each_node_after_the_one_around_it
    nodes = Sigfactory::Trees.nodes(Prism.parse("a(b { c })").value)
    assert_equal %i[a b c], nodes.grep(Prism::CallNode).map(&:name)
  end
end
