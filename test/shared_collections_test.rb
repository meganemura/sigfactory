# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/shared_collections"

# Which defs are held because other code may change the collection that a
# constant or a global they read holds.
class SharedCollectionsTest < Minitest::Test
  # The def that reads the list, on line 2, with what the checker says of it.
  GET = "class Q\n  def get = ARGV.last\nend\n"

  def last(type = "::Array[::String]")
    Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "last", kind: "typed", receiver: "const", receiver_type: type,
                                     reached: ["::Array#last"], arguments: [], keywords: {}, spread: nil)
  end

  def held(change, calls: [last], stores: Set.new, others: {})
    texts = { "a.rb" => GET, "b.rb" => change }
    Sigfactory::SharedCollections.new(texts, others).affected(calls, [], [], [], stores).first
  end

  def test_each_way_that_lets_go_of_the_list
    ["x = ARGV", "@x = ARGV", "add(ARGV)", "[ARGV]", "def list = ARGV\nlist", "def list = ARGV\nsend(name)", "def list = ARGV\nmethod(:list)", "def list = ARGV\ndef list = super", "def list = (return ARGV)", "x = $*", "ARGV << 1", "ARGV.map! { 1 }", "ARGV.send(:<<, 1)", "ARGV.tap { _1 << 1 }",
     "Object.const_get(:ARGV)", "x = nil || ARGV", "case ARGV\nin a then a << 1\nend", "alias $words $*"].each do |way|
      assert_includes held(way).keys, ["a.rb", 2], way
    end
  end

  def test_each_read_that_keeps_it
    ["ARGV.shift", "ARGV.map { 1 }", "[*ARGV] << 1", "a, b = ARGV", "puts 1 if ARGV.empty?", "ARGV.each { puts _1 }\n1", "x = ARGV.first", "Other::Thing", "\"\#{ARGV}\"", "def list = ARGV\ndef other = send(:size)"].each do |way|
      assert_empty held(way), way
    end
  end

  def test_a_store_the_checker_accepted_keeps_it
    assert_empty held("ARGV << \"a\"", stores: Set[["b.rb", 1, "<<"]])
  end

  def test_the_reason_names_the_place
    assert_equal "b.rb:2 may change what `ARGV` holds", held("1\nx = ARGV").fetch(["a.rb", 2])
  end

  def test_a_text_the_check_does_not_read_counts
    assert_equal [["a.rb", 2]], held("1", others: { "bin/run" => "x = ARGV" }).keys
  end

  def test_a_name_that_holds_no_collection_is_left_alone
    assert_empty held("x = ARGV", calls: [last("singleton(::ARGV)")])
  end

  def test_a_collection_of_collections_stands_for_its_count_alone
    assert_equal [["a.rb", 2]], held("1", calls: [last("::Array[::Array[::String]]")]).keys
  end
end
