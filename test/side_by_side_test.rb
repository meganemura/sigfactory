# frozen_string_literal: true

require "test_helper"
require "sigfactory/booted/side_by_side"

class SideBySideTest < Minitest::Test
  ITEMS = (0...(Sigfactory::SideBySide::SHORT + 7)).to_a

  def read(items, parts: 3, &) = Sigfactory::SideBySide.read(items, parts:, &)

  def test_every_item_is_read_once_whatever_the_number_of_parts
    [1, 2, 3, 5].each do |parts|
      read = read(ITEMS, parts:) { |part| [part.sort == part, part.map { [_1, nil, "\xff".b] }] }
      assert_equal parts, read.size
      assert(read.all?(&:first))
      assert_equal ITEMS, read.flat_map(&:last).map(&:first).sort
      assert_equal "\xff".b, read.last.last.last.last
    end
  end

  def test_a_short_list_and_the_first_part_are_read_in_this_process
    assert_equal [Process.pid], read([1, 2]) { Process.pid }
    pids = read(ITEMS) { Process.pid }
    assert_equal Process.pid, pids.first
    assert_equal 3, pids.uniq.size
  end

  # A child that dies, raises, or gives what cannot be copied has its part
  # read here, where an error shows as it would without parts.
  def test_the_part_of_a_child_that_gives_nothing_back_is_read_here
    here = Process.pid
    [-> { raise "no" }, -> { exit!(1) }, -> { -> {} }].each do |fails|
      found = read(ITEMS) { |part| Process.pid == here ? part : fails.call }
      assert_equal ITEMS, found.flatten.sort
    end
    assert_raises(ZeroDivisionError) { read(ITEMS) { |part| part.include?(1) ? 1 / 0 : part } }
  end
end
