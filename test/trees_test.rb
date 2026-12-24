# frozen_string_literal: true

require "test_helper"

# A text is parsed once for all the rules that read it.
class TreesTest < Minitest::Test
  LONG = "class Order\n#{"  def total = 1\n" * 20}end\n"

  def test_a_text_asked_for_again_gives_the_same_tree
    text = LONG.dup
    assert_same Sigfactory::Trees.of(text), Sigfactory::Trees.of(text)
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
end
