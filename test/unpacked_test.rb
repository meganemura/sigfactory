# frozen_string_literal: true

require "test_helper"

# The lists of a length the text gives, that a multiple assignment takes
# apart.
class UnpackedTest < Minitest::Test
  def found(text) = Sigfactory::Unpacked.scan(text).map { [_1.line, _1.start, _1.name, _1.count] }

  def test_a_list_as_long_as_its_targets_or_longer_is_found
    assert_equal [[1, [1, 7], "map", 2]], found("a, b = 2.times.map { Order.new }\n")
    assert_equal [[1, [1, 8], "map", 3]], found("é, @b = 3.times.map { |n| orders(n) }\n")
    assert_equal [[4, [2, 9], "map", 2]], found("def x\n  a, b = 2.times.map do\n    Order.new\n  end\nend\n")
    assert_equal [[1, [1, 7], "map", 2]], found("a, b = [x, y].map { |e| e.to_s }\n")
    assert_equal [[1, [1, 7], "create_list", 2]], found("a, b = create_list(:order, 2, :paid, name: 1)\n")
  end

  def test_a_list_of_another_length_or_one_not_sure_is_left_out
    [
      "a, b, c = 2.times.map { 1 }\n",
      "a, *b = 2.times.map { 1 }\n",
      "a, (b, c) = 2.times.map { [1, 2] }\n",
      "a, b = n.times.map { 1 }\n",
      "a, b = orders.map { 1 }\n",
      "a, b = [x, *y].map { 1 }\n",
      "a, b = 2.times.map { |n| break if n == 1; 1 }\n",
      "a, b = 2.times.map { |n| next if n == 1; 1 }\n",
      "a, b = 2.times.map(&:to_s)\n",
      "a, b = 2.times.map { 1 }.compact\n",
      "a, b = 2.times&.map { 1 }\n",
      "a, b = 2.times.map { 1 } if c\n",
      "a, b = 2.times.map { 1 } # two\n",
      "a, b = 20.times.map { 1 }\n",
      "a, b = Order.create_list(:order, 2)\n",
      "a, b = create_list(:order, n)\n",
      "a, b = 1, 2\n"
    ].each { |text| assert_empty found(text), text }
  end

  def test_the_item_is_one_the_checker_knows
    assert_equal "::Order", Sigfactory::Unpacked.item("::Array[::Order]")
    assert_equal "(::Array[::Order] | nil)", Sigfactory::Unpacked.item("::Array[(::Array[::Order] | nil)]")
    ["untyped", "::Array[untyped]", "::Array[::Hash[::Symbol, untyped]]", "::Set[::Order]", "(::Array[::Order] | nil)", "::Array[self]"].each { assert_nil Sigfactory::Unpacked.item(_1), _1 }
  end

  def test_the_note_stands_after_the_value
    text = "a, b = 2.times.map do\n  1\nend\nc, d = 2.times.map { 1 } # @type self: X"
    assert_equal text.sub("end\n", "end #: [::Integer, ::Integer]\n"), Sigfactory::Unpacked.noted(text, { 3 => "[::Integer, ::Integer]", 4 => "[::Integer, ::Integer]" })
    assert_same text, Sigfactory::Unpacked.noted(text, {})
  end
end
