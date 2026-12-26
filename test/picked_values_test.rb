# frozen_string_literal: true

require_relative "test_helper"

# A pick from a list written out is read as one of its elements, with every
# line and column where it was.
class PickedValuesTest < Minitest::Test
  NAMES = Sigfactory::PickedValues::NAMES

  # Each pick, as written and as the checker reads it.
  READ = {
    "[ soon, ends_at ].min" => "[ soon, ends_at ][0] ",
    "[count, 0].max.megabytes" => "[count, 0][0] .megabytes",
    "%w[red blue].sample.upcase" => "%w[red blue][0]    .upcase",
    "[{**opts}].first" => "[{**opts}][0]   ",
    "[key: 1, **opts].last" => "[key: 1, **opts][0]  ",
    "[1, **opts].min" => "[1, **opts][0] ",
    "[*rest, 1].last" => "[*rest, 1][0]  ",
    "[[a, 1].max, 9].min" => "[[a, 1][0] , 9][0] ",
    "call([\"é\", b].first)" => "call([\"é\", b][0]   )",
    "\"\#{[a, b].min}\"" => "\"\#{[a, b][0] }\""
  }.freeze

  # What may give nil, another value, or is not on the list.
  KEPT = ["[**opts].first", "[*nil, **opts].last", "[**a, **b].sample", "[].min", "[*rest].min", "[a, b].min(2)", "[a, b].min { |x, y| y <=> x }", "[a, b].max(&by)", "[a, b]&.min", "[a, b]\n  .min", "[a, b].min()",
          "[a, b].sum", "list.min", "\"[a, b].min\"", "[a, b].min ==="].freeze

  def test_a_pick_from_a_written_list_reads_as_an_element
    READ.each do |text, read|
      assert_equal read, Sigfactory::PickedValues.written(text, NAMES)
      assert_equal text.length, read.length
    end
  end

  def test_any_other_text_stays
    KEPT.each { assert_equal _1, Sigfactory::PickedValues.written(_1, NAMES) }
  end

  def test_a_pick_that_the_caller_does_not_name_stays
    assert_equal "[a, b].min + [a, b][0] ", Sigfactory::PickedValues.written("[a, b].min + [a, b].max", [:max])
  end

  # The rounds read a method that only they declare, in as much room.
  def test_the_rounds_read_methods_of_their_own
    read = Sigfactory::PickedValues.written("[a, b].min + [a, b].sample", NAMES, rounds: true)
    assert_equal "[a, b].mi_ + [a, b].sa_   ", read
    assert_equal "[a, b].min + [a, b].sample", Sigfactory::PickedValues.unwritten(read)
    assert_equal "[a, b].last", Sigfactory::PickedValues.unwritten("[a, b].la_")
    NAMES.each { assert_operator Sigfactory::PickedValues::ELEMENTS.fetch(_1).length, :<=, _1.length }
  end

  # The index gives what Ruby's own signatures say of an element, which may
  # be nil only where the element may.
  def test_ruby_gives_one_of_the_elements
    lists = [[3, 1], [nil], [nil, nil], ["b", "a", "c"]]
    lists.each { |list| NAMES.each { |name| assert_includes list, list.public_send(name) } }
  end
end
