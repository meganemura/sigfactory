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

  # Ruby takes such a string, and a pattern held against it raises.
  def test_each_literal_of_a_tree_is_valid_text
    ['"\xFF"', '%W[\xFFa b]', '"a#{b}\377"', "<<~TEXT\n  \\xFE\nTEXT\n", '`\xFF`', "# caf\xE9\n'\xE9'"].each do |text|
      [Sigfactory::Trees.parse(text), Sigfactory::Trees.of("#{text}\n#{"a = 1\n" * 40}")].each do |result|
        literals = Sigfactory::Trees.nodes(result.value).select { _1.respond_to?(:unescaped) }
        refute_empty literals
        assert literals.all? { _1.unescaped.valid_encoding? }, text
        assert literals.any? { _1.unescaped.include?("\u{FFFD}") }, text
      end
    end
  end

  def test_a_valid_literal_stays_as_it_is
    assert_equal ["\u3042b\n"], Sigfactory::Trees.nodes(Sigfactory::Trees.parse('"\xE3\x81\x82b\n"').value).grep(Prism::StringNode).map(&:unescaped)
  end

  # The others read Prism itself for a digest of a body, where each byte counts.
  # data_shapes stands alone, so that it can become a gem of its own.
  def test_no_rule_asks_prism_itself
    raw = Dir.glob("lib/**/*.rb", base: File.expand_path("..", __dir__)).select { File.read(File.expand_path("../#{_1}", __dir__)).match?(/^[^#\n]*\bPrism\.parse\(/) }
    raw.reject! { _1.start_with?("lib/sigfactory/data_shapes/") }
    assert_equal %w[bodies definitions every_answer trees].map { "lib/sigfactory/#{_1}.rb" }, raw.sort
  end
end
