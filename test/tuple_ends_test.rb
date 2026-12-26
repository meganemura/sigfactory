# frozen_string_literal: true

require "test_helper"
require "sigfactory/parameters"
require "sigfactory/ends/tuple_ends"
require "hegel"

# Which defs give a new list of one fixed length, and when the tuple of one
# stands, as Workspace asks it.
class TupleEndsTest < Minitest::Test
  include Hegel::Syntax::Methods
  T = Sigfactory::TupleEnds
  P = Sigfactory::Parameters
  PAIR = "[::Integer, ::String]"

  def sizes(text) = T.scan(text).to_h { [_1.name, _1.size] }

  def call(name, receiver_type: PAIR, arguments: [], receiver: "lvar", spread: nil, keywords: {}, line: 2)
    P::Call.new(path: "a.rb", line: line, name: name, kind: "typed", receiver: receiver, receiver_type: receiver_type, reached: [],
                arguments: arguments, keywords: keywords, spread: spread)
  end

  def changed?(*calls, kept: [], passed: Set.new) = T.changed?(PAIR, calls, kept, passed)

  def test_the_defs_whose_every_exit_is_a_list_of_one_length
    assert_equal({ "pair" => 2, "early" => 2, "maybe" => 2, "raising" => 3, "branches" => 2 }, sizes(<<~RUBY))
      def pair = [count, "a"]
      def early
        return 1, "a" if done?
        [2, name]
      end
      def maybe
        return if done?
        [2, name]
      end
      def raising
        raise "no" unless done?
        case kind
        when :a then [1, 2, name]
        else fail
        end
      end
      def branches
        if done? then [1, name] else [2, name] end
      end
    RUBY
  end

  def test_any_other_exit_keeps_the_def_out
    assert_empty sizes(<<~RUBY)
      def lengths = done? ? [1, name] : [1, name, 3]
      def spread = [1, *names]
      def one = [name]
      def inner = [[1, name], :b]
      def symbols = [:id, :name]
      def kept = (@pair ||= [1, name])
      def frozen = [1, name].freeze
      def local
        pair = [1, name]
        pair
      end
      def other
        return names if done?
        [1, name]
      end
      def nothing = nil
    RUBY
  end

  def test_the_exits_join_place_by_place
    assert_equal "[::Integer | ::Symbol, ::String]", T.joined([PAIR, "[::Symbol, ::String]", "bot"], 2)
    assert_equal "[::Integer | nil, ::String]", T.joined(["[::Integer | nil, ::String]"], 2)
    assert_nil T.joined(["[::Integer, nil]", "[nil, ::String]"], 2)
    assert_equal "[::Integer, ::String] | nil", T.joined([PAIR, "nil"], 2)
    assert_nil T.joined([PAIR, "::Array[::Integer]"], 2)
    assert_nil T.joined(["[::Integer, untyped]"], 2)
    assert_nil T.joined([PAIR], 3)
  end

  def test_a_tuple_that_lost_or_gained_a_type_does_not_replace_the_array
    assert T.same?(PAIR, "::Array[::Integer | ::String]")
    refute T.same?(PAIR, "::Array[::Integer | ::String | ::Symbol]")
    refute T.same?(PAIR, "::Array[::Integer]")
    refute T.same?(PAIR, "::Array[::Integer | ::String] | nil")
  end

  # The type of the joined exits is the one of its places together.
  def test_the_places_of_a_tuple_say_what_their_array_says
    Hegel.test do |tc|
      names = tc.draw(arrays(sampled_from(%w[::Integer ::String ::Symbol ::Float nil]), min_size: 2, max_size: 5))
      tuple = T.joined(["[#{names.join(", ")}]"], names.size)
      assert_equal "[#{names.join(", ")}]", tuple
      assert T.same?(tuple, "::Array[#{names.uniq.join(" | ")}]")
    end
  end

  def test_a_read_keeps_the_tuple
    refute changed?(call("first"), call("[]", arguments: [["int", "::Integer"]]), call("each"), call("shift", receiver_type: "::Array[::Integer]"))
  end

  def test_a_use_that_may_change_the_list_or_that_the_checker_refuses
    assert changed?(call("shift"))
    assert changed?(call("first", arguments: [["int", "::Integer"]]))
    assert changed?(call("[]", arguments: [["lvar", "untyped"]]))
    assert changed?(call("puts", receiver_type: nil, arguments: [["lvar", PAIR]]))
    assert changed?(call("puts", receiver_type: nil, keywords: { "of" => "::Array[#{PAIR}]" }))
    assert changed?(call("map"), passed: Set[["a.rb", 2, "map"]])
  end

  def test_a_comparison_hands_the_list_to_an_argument_that_is_no_list
    refute changed?(call("==", arguments: [["array", "::Array[::Integer]"]]), call("==", arguments: [["nil", "nil"]]))
    assert changed?(call("==", arguments: [["lvar", "::Crate"]]))
    assert changed?(call("!=", arguments: [["lvar", "untyped"]]))
  end

  def test_the_methods_whose_value_a_call_spreads
    assert_equal %w[pair name other], T.spread("takes(1, *pair)\n[*(name || other)]\nplain")
  end

  # The checker gives none of these values the type of the tuple.
  def test_a_local_whose_value_goes_on_is_another_name
    names = ->(body) { T.scopes("def m\n  got = pair\n  #{body}\nend").flat_map { _1.names.to_a } }
    ["(got.size > 1 ? got : other).reverse!", "(found || got).reverse!", "[1].each { break got }", "while true do break got end", "takes(*got)", "got.reverse!",
     "return got\nensure\n  got.reverse!", "return got\nensure\n  takes(got)"].each { assert_includes names.call(_1), "got", _1 }
    ["got.first", "(got).last", "return got\nensure\n  got.first", "first, second = got", "puts 1 if got", "[*got].reverse!"].each { refute_includes names.call(_1), "got", _1 }
  end

  def test_the_locals_that_may_get_another_name
    names = ->(text) { T.scopes(text).find { _1.names.any? }&.names.to_a.sort }
    assert_equal ["a"], names.call("def m\n  a = pair\n  $kept = a\nend")
    assert_equal ["a"], names.call("def m\n  a = pair\n  b = given || a\nend")
    assert_equal ["it"], names.call("def m\n  pairs.each { $kept = it }\nend")
    assert_equal ["_1"], names.call("def m\n  pairs.each { $kept = _1 }\nend")
    assert_empty names.call("def m\n  a = pair\n  a.first\n  x, y = a\n  a\nend")
    assert T.scopes("def m\n  pairs.each { |a| $kept = a }\nend").any?(&:blocks)
  end
end
