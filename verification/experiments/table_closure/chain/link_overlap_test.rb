# frozen_string_literal: true

require "minitest/autorun"
require_relative "link_overlap"

class LinkOverlapTest < Minitest::Test
  def test_promotion_does_not_count_as_new_coverage
    delta = Chain::LinkOverlap.differences([Set[:a], Set[:b, :c]], [Set[:a, :b, :d], Set[:e]])
    assert_equal Set[:d, :e], delta[:added]
    assert_equal Set[:c], delta[:lost]
    assert_equal Set[:b], delta[:promoted]
    assert_equal Set[:e], delta[:new_followers]
  end
end
