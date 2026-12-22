# frozen_string_literal: true

require "test_helper"

# A refusal that comes only from the overload the checker took for an
# untyped argument is not reported, and every other one is. Each test runs
# with the checker the run uses, so both are held to the same lines.
class OtherOverloadsTest < Minitest::Test
  # Each def of the class with its parameters' types, and what the check
  # prints for it, without the path.
  def lines(ruby, rbs)
    source = "class Probe\n#{ruby.gsub(/^(?=.)/, "  ")}end\n"
    signature = "class Probe\n#{rbs.gsub(/^/, "  ")}end\n"
    Probe.check(source, rbs: signature).map { |row| "#{row.line}: #{row.message}" }
  end

  def test_a_value_that_another_overload_makes_right_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def with_no_else(order, q:)
        if q
          delta = 10 - (q || 0)
          order.line_items.build(quantity: delta)
        end
      end

      def in_place(order, q:)
        order.line_items.build(quantity: 10 - (q || 0))
      end

      def one_step_on(order, q:)
        delta = 10 - q
        total = delta * 2
        order.line_items.build(quantity: total)
      end

      def either(order, q:, flag:)
        order.line_items.build(quantity: flag ? 10 - q : 3)
      end

      def records(order, ids)
        wanted = Order.find(ids)
        [[order] - wanted, wanted - [order], [order] - Order.find(ids), wanted.each { _1 }, wanted.first]
      end

      def in_a_block(order, ids)
        wanted = Order.find(ids)
        3.times { wanted.each { |one| one.note } }
      end
    RUBY
      def with_no_else: (Order order, q: untyped) -> untyped
      def in_place: (Order order, q: untyped) -> untyped
      def one_step_on: (Order order, q: untyped) -> untyped
      def either: (Order order, q: untyped, flag: bool) -> untyped
      def records: (Order order, untyped ids) -> untyped
      def in_a_block: (Order order, untyped ids) -> untyped
    RBS
  end

  # `find` gives one Order or an Array of them, and neither answers nmae.
  def test_a_name_that_no_overload_answers_is_refused
    assert_equal ["3: Type `::Order` does not have method `nmae`", "8: Type `::Order` does not have method `nmae`"], lines(<<~RUBY, <<~RBS)
      def misspelled(id)
        Order.find(id).nmae
      end

      def misspelled_in_a_local(id)
        order = Order.find(id)
        order.nmae
      end
    RUBY
      def misspelled: (untyped id) -> untyped
      def misspelled_in_a_local: (untyped id) -> untyped
    RBS
  end

  def test_another_argument_that_is_wrong_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def no_column(order, q:)
        order.line_items.build(quantity: 10 - q, nope: 1)
      end

      def wrong_type(order, q:)
        delta = 10 - q
        order.line_items.build(quantity: delta, sku: 1)
      end
    RUBY
      def no_column: (Order order, q: untyped) -> untyped
      def wrong_type: (Order order, q: untyped) -> untyped
    RBS
    assert_equal ["3: LineItem has no column nope. (columns: id, order_id, sku, quantity, unit_price, created_at, updated_at)", "8: LineItem.sku takes String, not Integer."], found
  end

  # An Array of orders answers `first` and `map`, but not with these arguments.
  def test_a_name_that_another_overload_answers_with_other_arguments_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids)
        wanted = Order.find(ids)
        wanted.first(1, 2)
        wanted.first("bad")
        wanted.map(1) { |one| one }
        wanted&.first("bad")
        wanted.first(*[1, 2])
        [wanted.first, wanted.first(1), wanted.map { |one| one }, wanted&.first(1)]
      end
    RUBY
      def calls: (untyped ids) -> untyped
    RBS
    assert_equal [4, 5, 6, 7, 8], found.map(&:to_i), found.join("\n")
  end

  # `map` of an Array of orders takes a block, and 42 is none. A `&value`
  # whose proc the types do not show may be wrong too, so it stays refused.
  def test_a_block_that_another_overload_does_not_take_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids, name, one, two)
        wanted = Order.find(ids)
        wanted.map(&42)
        wanted.each(&"x")
        wanted.each_with_index(&true)
        wanted.map(&:nmae)
        wanted.each_with_index(&:id)
        wanted.map(&name)
        wanted.map(&two)
        wanted.map(&method(:text_of))
        wanted.map(&method(:nmae))
        wanted.first(&one)
        wanted.map(&42)&.first
        wanted.fetch("bad") { 3 }
        wanted.fetch_values("bad") { 3 }
        wanted.fetch(name) { 3 }
        wanted.each_slice("bad") { |some| some }
      end
    RUBY
      def calls: (untyped ids, Symbol name, ^(Order) -> String one, ^(Order, Integer) -> String two) -> untyped
      def text_of: (String) -> String
    RBS
    assert_equal [*4..18], found.map(&:to_i).uniq, found.join("\n")
  end

  def test_a_block_that_another_overload_takes_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def calls(ids, one, any, &block)
        wanted = Order.find(ids)
        wanted.map(&:id)
        wanted.map(&one)
        wanted.map(&any)
        wanted.map(&nil)
        wanted.map(&->(order) { order })
        wanted.map(&method(:text_of))
        wanted.each(&block)
        wanted.each_with_index { |order, index| [order, index] }
        wanted.fetch(0) { 3 }
        wanted.fetch_values(0, 1) { 3 }
        wanted.each_slice(2) { |some| some }
        wanted.each_with_object([]) { |order, all| all << order }
      end
    RUBY
      def calls: (untyped ids, ^(Order) -> String one, untyped any) { (Order) -> void } -> untyped
      def text_of: (Order) -> String
    RBS
  end

  # Each order of the array lacks `nmae`, whichever way the block names it.
  def test_a_wrong_call_on_what_a_block_is_given_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def calls(ids)
        wanted = Order.find(ids)
        wanted.map { |one| one.nmae }
        wanted.map { _1.nmae }
        wanted.map { it.nmae }
        wanted.each { |one| one.note.to_s if one.nmae }
        wanted.each_with_index { |one, index| [one.id, index.nmae] }
        wanted.each { |one| 3.times { one.nmae } }
        wanted.each { |one| one.tap { |same| same.nmae } }
        wanted.each { |one| one.update(1, 2, 3) }
        wanted.each do |one|
          one.note
          one&.nmae
        end
      end
    RUBY
      def calls: (untyped ids) -> untyped
    RBS
    assert_equal [*4..12], found.map(&:to_i).uniq, found.join("\n")
  end

  # What the types do not settle keeps no refusal: the name is another
  # value, the body asks what it is, or the block takes the value apart.
  def test_a_block_whose_calls_may_be_right_is_not_refused
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def calls(ids, text)
        wanted = Order.find(ids)
        wanted.each { |one| one.note }
        wanted.each { |one| one.update(note: text) }
        wanted.each { |one| one.update(note: "a", customer: one.customer) }
        wanted.each { |one| one.line_items.each { |item| item.quantity } }
        wanted.each { |one| one.note = text }
        wanted.each { |one| one = one.note; one.upcase }
        wanted.each { |one| one.nmae if one.respond_to?(:nmae) }
        wanted.each { |one| ["a"].each { |one| one.upcase } }
        wanted.each_slice(2) { |one, two| [one.note, two.note] }
        wanted.each_with_index { |one, index| one.note if index + 1 > 2 }
        wanted.each_with_object({}) { |one, all| all[one.id] = one }
        wanted.sort_by { |one| [one.id, one.note.to_s] }
        wanted.sum { |one| one.id }
        wanted.fetch(0) { |index| index + 1 }
      end
    RUBY
      def calls: (untyped ids, untyped text) -> untyped
    RBS
  end

  # `pair` takes one Order and an Array of them. No choice makes one value
  # both, however the code hands it on.
  def test_a_value_read_twice_is_one_value
    found = lines(<<~RUBY, <<~RBS)
      def twice(ids)
        wanted = Order.find(ids)
        copy = wanted
        pair(wanted, wanted)
        pair(wanted, copy)
        pair(copy, wanted)
        pair(same(wanted), wanted)
        pair((wanted if ids) || wanted, wanted)
        [wanted].each { |one| pair(one, wanted) }
        [wanted].each { pair(_1, wanted) }
      end

      def unpacked(ids)
        wanted = Order.find(ids)
        one, two = wanted, 1
        pair(one, wanted) if two
      end

      def same_call(ids)
        pair(Order.find(ids), Order.find(ids))
      end

      def same_argument(ids)
        copy = ids
        pair(Order.find(ids), Order.find(copy))
      end

      def two_types_of_one(order, q:)
        order.line_items.build(quantity: 10 - q, sku: decimal(q))
      end
    RUBY
      def twice: (untyped ids) -> untyped
      def unpacked: (untyped ids) -> untyped
      def same_call: (untyped ids) -> untyped
      def same_argument: (untyped ids) -> untyped
      def two_types_of_one: (Order order, q: untyped) -> untyped
      def pair: (Order, Array[Order]) -> void
      def same: [T] (T) -> T
      def decimal: (BigDecimal) -> String
    RBS
    assert_equal [5, 6, 7, 8, 9, 10, 11, 17, 21, 26, 30], found.map(&:to_i), found.join("\n")
  end

  def test_a_value_read_twice_is_not_refused_where_one_choice_is_right
    assert_equal [], lines(<<~RUBY, <<~RBS)
      def two_columns(order, q:)
        order.line_items.build(quantity: 10 - q, order_id: 5 - q)
      end

      def with_its_text(order, q:)
        delta = 10 - q
        order.line_items.build(quantity: delta, sku: delta.to_s)
        order.line_items.build(quantity: delta, sku: "\#{delta}")
        order.line_items.build(quantity: delta, sku: order.note || q.to_s)
      end

      def with_itself(ids)
        wanted = Order.find(ids)
        wanted - wanted
      end

      def two_values(order, one, many)
        found = Order.find(many)
        pair(order, found)
        pair(Order.find(one), found)
        pair(found.first || order, found)
      end
    RUBY
      def two_columns: (Order order, q: untyped) -> untyped
      def with_its_text: (Order order, q: untyped) -> untyped
      def with_itself: (untyped ids) -> untyped
      def two_values: (Order order, untyped one, untyped many) -> untyped
      def pair: (Order, Array[Order]) -> void
    RBS
  end

  # A type that no untyped argument chose, a local written again, a branch
  # that chose nothing, a block's parameter of the local's name, and a
  # parameter written on one way only.
  def test_a_value_that_no_choice_made_is_refused
    found = lines(<<~RUBY, <<~RBS)
      def typed(order)
        [order] - Order.find(1)
      end

      def written_again(order, ids)
        wanted = Order.find(ids)
        wanted.each { _1 }
        wanted = 1
        [order] - wanted
      end

      def one_branch(order, ids, flag)
        wanted = flag ? Order.find(ids) : Order.new
        [order] - wanted
      end

      def block_parameter(order, ids)
        wanted = Order.find(ids)
        [order].each { |wanted| wanted.each { _1 } }
        wanted
      end

      def parameter(order, ids, flag)
        order = Order.find(ids) if flag
        order.each { _1 }
      end
    RUBY
      def typed: (Order order) -> untyped
      def written_again: (Order order, untyped ids) -> untyped
      def one_branch: (Order order, untyped ids, bool flag) -> untyped
      def block_parameter: (Order order, untyped ids) -> untyped
      def parameter: (Order order, untyped ids, bool flag) -> untyped
    RBS
    assert_equal [3, 10, 15, 20, 26], found.map { _1.to_i }.uniq, found.join("\n")
  end
end
