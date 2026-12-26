# frozen_string_literal: true

require "test_helper"
require "sigfactory/signed_lists"

# Which defs are held because other code may change the list that a method
# gives whose type a person wrote.
class SignedListsTest < Minitest::Test
  # The def that reads the list, on line 2, with what the checker says of it.
  GET = "class Q\n  def get = Src.new.items.last\nend\n"
  SRC = "class Src\n  def initialize = @items = [1]\n  def items = @items\nend\n"

  def row(name, receiver, reached, line: 2, path: "a.rb")
    Sigfactory::Parameters::Call.new(path:, line:, name:, kind: "typed", receiver: "call", receiver_type: receiver, reached: [reached], arguments: [], keywords: {}, spread: nil)
  end

  def held(change, src: SRC, stores: Set.new, others: {}, nested: false)
    calls = [row("items", "::Src", "::Src#items"), row("last", "::Array[::Integer]", "::Array#last")]
    texts = { "a.rb" => GET, "b.rb" => change, "src.rb" => src }
    Sigfactory::SignedLists.new(texts, others, { items: nested }, Set["::Src#items"]).affected(calls, stores).first
  end

  def test_the_report_follows_reads_past_computed_names
    texts = { "a.rb" => GET, "b.rb" => "o.send(name)\no.public_send(other)\no.items << 1", "src.rb" => SRC }
    lists = Sigfactory::SignedLists.new(texts, {}, { items: false }, Set["::Src#items"])
    calls = [row("items", "::Src", "::Src#items"), row("last", "::Array[::Integer]", "::Array#last")]
    first = lists.affected(calls, Set.new).first.fetch(["a.rb", 2])
    assert_equal "b.rb:1 may change the collection that `items` gives", first
    assert_equal %w[b.rb:1 b.rb:2 b.rb:3], lists.changes(calls, Set.new, [first]).fetch(first).map { _1.split.first }
    assert_equal first, lists.affected(calls, Set.new).first.fetch(["a.rb", 2])
  end

  def test_each_way_that_lets_go_of_the_list
    ["o.items << 1", "x = o.items\nx << 1", "@x = o.items\n@x << 1", "add(o.items)", "[o.items]", "o.items.map! { 1 }", "o.items.tap { _1 << 1 }", "o.send(:items) << 1", "o.send(name) << 1",
     "o.method(:items)", "[o].map(&:items)", "o.items[0] = 1", "a, b = o.items, 1\na << 1", "def list = o.items\nlist"].each do |way|
      assert_includes held(way).keys, ["a.rb", 2], way
    end
  end

  def test_each_read_that_keeps_it
    ["o.items.size", "o.items.map { 1 }", "[*o.items] << 1", "o.items.each { puts _1 }\n1", "x = o.items.first", "x = o.items\nputs x.size", "other.rows << 1", "@x = o.items\nputs @x.size"].each do |way|
      assert_empty held(way), way
    end
  end

  def test_the_variable_the_method_gives_counts
    assert_includes held("1", src: SRC.sub(/end\n\z/, "  def add(v) = @items << v\nend\n")).keys, ["a.rb", 2]
  end

  # The def that reads the list of a library's object, on line 2.
  def shared(change, reached: "::Exception#backtrace")
    texts = { "a.rb" => "class Q\n  def get(e) = e.backtrace.last\nend\n", "b.rb" => change }
    listed = Sigfactory::Declarations.listing(["class Exception\n  def backtrace: () -> Array[String]?\nend\nclass Array[T]\n  def rotate: () -> Array[String]\nend\n"])
    calls = [row("backtrace", "::Exception", reached), row("last", "::Array[::String]", "::Array#last")]
    Sigfactory::SignedLists.new(texts, {}, {}, Set.new, shared: listed).affected(calls, Set.new).first
  end

  def test_a_list_that_a_library_hands_out_is_asked_the_same
    assert_equal [["a.rb", 2], ["b.rb", 1]], shared("def add(e) = e.backtrace << 1").keys
    assert_empty shared("def size(e) = e.backtrace.size")
    assert_empty shared("def add(e) = e.backtrace << 1", reached: "::Own#backtrace")
  end

  def test_the_methods_that_make_a_new_list_each_time_do
    { "::Module#ancestors" => -> { String.ancestors }, "::Method#parameters" => -> { method(:puts).parameters }, "::Thread#keys" => -> { Thread.current.keys },
      "::Process.groups" => -> { Process.groups }, "::Encoding#names" => -> { Encoding::UTF_8.names }, "::String#split" => -> { "a b".split },
      "::Kernel#caller" => -> { caller }, "::Dir.glob" => -> { Dir.glob("*") }, "::Signal.list" => -> { Signal.list } }.each do |name, call|
      assert_match Sigfactory::SignedLists::NEW, name
      refute_same call.call, call.call, name
    end
    ["::Exception#backtrace", "::Exception#backtrace_locations", "::Method#source_location", "::Gem.path", "::Fiber#storage", "::CSV#headers", "::CGI#params"].each { refute_match Sigfactory::SignedLists::NEW, _1 }
  end

  def test_an_element_that_is_a_list_counts
    assert_empty held("x = o.items.first\nx << 1")
    assert_includes held("x = o.items.first\nx << 1", nested: true).keys, ["a.rb", 2]
  end

  def test_a_store_the_checker_accepted_keeps_it
    assert_empty held("o.items << 1", stores: Set[["b.rb", 1, "<<"]])
  end

  def test_a_text_the_check_does_not_read_counts
    assert_equal [["a.rb", 2]], held("1", others: { "bin/run" => "Src.new.items << 1" }).keys
  end

  def test_the_methods_of_a_signature_that_give_a_collection
    names, full = Sigfactory::Declarations.listing([<<~RBS])
      class Src
        def items: () -> Array[Integer]
        def rows: () -> Array[Array[Integer]]
        def self.all: () -> ::Set[Src]
        def size: () -> Integer
        def any: () -> Array[untyped]
        attr_reader ids: Ids
        class Ids < Array[Integer]
        end
      end
    RBS
    assert_equal({ items: false, rows: true, all: false, ids: true }, names)
    assert_equal Set["::Src#items", "::Src#rows", "::Src.all", "::Src#ids"], full
  end
end
