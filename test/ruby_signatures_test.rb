# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/ruby_signatures"

# Which calls of Ruby's own methods hold no type, by what the checkers say of
# each. The probes of test/probes/ruby-signatures run the whole, with the
# value that Ruby gives.
class RubySignaturesTest < Minitest::Test
  LAZY = "::Enumerator::Lazy[::Integer, void]"
  EACH = "::Enumerator[::Integer, ::Array[::Integer]]"

  def reason(name, reached, type: nil, arguments: [], kind: "typed", parents: {}, coerces: false, compares: false)
    call = Sigfactory::Parameters::Call.new(path: "box.rb", line: 2, name:, kind:, receiver: nil, receiver_type: type, reached: [reached], arguments:, keywords: {}, spread: nil)
    hierarchy = Sigfactory::Receivers.hierarchy(parents:, modules: Set.new, mixins: {})
    Sigfactory::RubySignatures.wrong([call], hierarchy, coerces:, compares:).first&.last
  end

  def test_literal_orders_require_both_lists_and_an_unambiguous_line
    source = <<~'RUBY'
      ["a"] <=> ["b"]
      [:a] <=> [:b]
      [[1]] <=> [[2]]
      [Key.new] <=> [2]
      ["a"] <=> make
      [*keys] <=> []
      [:a] <=> [:b]; [Key.new] <=> [2]
      [1] <=> [1, Key.new]
      ["a"] <=>
        ["b"]
      [
        "a"
      ] <=> ["b"]
      ["a"] <=>
        ["b"]; [Key.new] <=> [2]
    RUBY
    places = Sigfactory::RubySignatures.literal_orders("sample.rb" => source)
    assert_equal [1, 2, 3, 9, 11, 13].map { ["sample.rb", _1] }.to_set, places
  end

  def test_the_comparison_of_two_arrays_can_give_an_element_result
    order = lambda do |left, right, owner = "Array", compares = true|
      reason("<=>", "::#{owner}#<=>", type: left, arguments: [["array", right]], compares:)
    end
    keys = "::Array[::Key]"
    numbers = "::Array[::Integer]"
    assert_match(/elements' comparison/, order.call(keys, numbers))
    assert_match(/elements' comparison/, order.call(numbers, keys))
    assert_match(/elements' comparison/, order.call("::Array[#{keys}]", "::Array[#{numbers}]"))
    assert_nil order.call(keys, numbers, "Array", false)
    assert_nil order.call(keys, numbers, "Shelf")
    assert_nil order.call(numbers, "::Array[::Float]")
  end

  def test_writing_past_the_end_of_an_array_can_leave_nil_in_the_gap
    index = ["int", "::Integer"]
    value = ["str", "::String"]
    span = ["irange", "::Range[::Integer]"]
    [["insert", [index, value]], ["insert", [index, value, value]], ["fill", [value, index, index]],
     ["fill", [span]], ["fill", [value, span]], ["fill", [index, index]]].each do |name, args|
      assert_match(/padded with nil/, reason(name, "::Array##{name}", arguments: args))
      assert_nil reason(name, "::Box##{name}", arguments: args)
      assert_nil reason(name, "::Array##{name}", arguments: args, kind: "untyped")
    end
    assert_nil reason("fill", "::Array#fill", arguments: [value])
    assert_nil reason("insert", "::Array#insert", arguments: [index])
  end

  def test_an_integer_range_can_step_by_a_fraction
    %w[step %].each do |name|
      target = "::Range##{name}"
      [["float", "::Float"], ["lvar", "::Rational"], ["send", "untyped"], ["lvar", "(::Float | ::Integer)"]].each do |arg|
        assert_match(/between the endpoints/, reason(name, target, type: "::Range[::Integer]", arguments: [arg]))
        assert_nil reason(name, "::Counter##{name}", arguments: [arg])
      end
      assert_nil reason(name, target, arguments: [["int", "(::Numeric | ::int)"]])
      assert_nil reason(name, target, arguments: [["lvar", "::Integer"]])
      assert_nil reason(name, target, type: "::Range[::Float]", arguments: [["float", "::Float"]])
      assert_nil reason(name, target, type: "::Range[::Rational]", arguments: [["rational", "::Rational"]])
      assert_match(/between the endpoints/, reason(name, target, type: "::Range[::Rational]", arguments: [["float", "::Float"]]))
    end
    assert_nil reason("step", "::Range#step")
  end

  def test_a_fold_with_no_start_may_give_nil
    assert_equal "`inject` on line 2 gives nil where there is nothing to fold, which Ruby's signature does not say", reason("inject", "::Enumerable#inject", type: "::Array[::Integer]")
    assert_nil reason("inject", "::Enumerable#inject", type: "::Array[::Integer]", arguments: [["int", "::Integer"]])
    assert_nil reason("inject", "::Ledger#inject", type: "::Ledger")
    assert_nil reason("inject", "::Enumerable#inject", type: "::Array[::Integer]", kind: "untyped")
  end

  def test_a_comparison_that_ruby_answers_with_nil
    assert_equal "`<` on line 2 gives nil for a class of another line, which Ruby's signature does not say", reason("<", "::Module#<", type: "singleton(::Box)")
    assert_nil reason("<", "::Integer#<", type: "::Integer")
  end

  # Ruby asks the other object's `coerce` for a pair, and gives what the
  # operator gives on the two.
  def test_an_operator_of_a_number_with_an_object_that_coerces
    told = "`<=>` on line 2 gives what the `coerce` of the other object leads to, which Ruby's signature does not say"
    ["::Id", "untyped", "::Integer | ::Id"].each { |type| assert_equal told, reason("<=>", "::Integer#<=>", arguments: [["value", type]], coerces: true), type }
    ["::Integer", "2", "::Float | ::Integer"].each { |type| assert_nil reason("<=>", "::Integer#<=>", arguments: [["value", type]], coerces: true), type }
    assert_nil reason("<=>", "::Integer#<=>", arguments: [["value", "untyped"]])
    assert_nil reason("<=>", "::String#<=>", arguments: [["value", "untyped"]], coerces: true)
  end

  def test_the_size_of_an_enumerator_is_what_its_block_says
    assert_equal "`size` on line 2 gives what a block says, which Ruby's signature does not say", reason("size", "::Enumerator#size")
  end

  def test_a_lazy_gives_another_lazy_and_an_enumerator_an_array
    assert_equal "`map` on line 2 gives another Lazy, which Ruby's signature does not say", reason("map", "::Enumerable#map", type: LAZY)
    assert_equal "`map` on line 2 gives another Lazy, which Ruby's signature does not say", reason("map", "::Enumerable#map", type: "(::Set[::Integer] | #{LAZY})")
    assert_nil reason("map", "::Enumerable#map", type: EACH)
    assert_nil reason("map", "::Enumerable#map", type: "(::Set[::Integer] | nil)")
    assert_nil reason("first", "::Enumerable#first", type: LAZY)
  end

  def test_an_enumerator_hands_on_what_it_was_made_of
    assert_equal "`each_with_index` on line 2 gives what the enumerator was made of gives, which Ruby's signature does not say", reason("each_with_index", "::Enumerable#each_with_index", type: EACH)
    assert_nil reason("each_with_index", "::Enumerable#each_with_index", type: "::Array[::Integer]")
  end

  # The checkers print a class of the project by its name, or as `self`, and
  # a type that a signature file names by that name.
  def test_a_type_that_does_not_show_whether_it_is_a_lazy
    below = { "Rows" => "Enumerator::Lazy" }
    assert_equal "`map` on line 2 gives another Lazy, which Ruby's signature does not say", reason("map", "::Enumerable#map", parents: below)
    assert_nil reason("map", "::Enumerable#map", parents: { "Rows" => "Array" })
    assert_equal "`map` on line 2 gives another Lazy, which Ruby's signature does not say", reason("map", "::Enumerable#map", type: "::Shop::rows")
    assert_nil reason("map", "::Enumerable#map", type: "::Order::ActiveRecord_Relation")
    # nil and the booleans are no names that a signature file gives.
    assert_nil reason("map", "::Enumerable#map", type: "(::Hash[untyped, untyped] | nil)")
  end

  def test_a_list_of_enumerators
    assert_equal "`map` on line 2 gives what `&:name` calls on an enumerator, which Ruby's signature does not say", reason("map", "::Array#map", type: "::Array[#{LAZY}]")
  end
end
