# frozen_string_literal: true

require "minitest/autorun"
require_relative "review_floor"

class ReviewFloorTest < Minitest::Test
  def test_one_token_per_definition_and_per_app
    rows = { "p:::Shop#sell(x)" => [:incoming, []], "p:::Shop#sell(y)" => [:incoming, []],
             "m:::Shop#run" => [:send, []], "a" => [:priced, ["A"]], "b" => [:priced, ["A","B"]] }
    all = Chain::ReviewFloor.bound([rows,rows], %i[incoming send priced])
    assert_equal({ free: 0, groups: 6, covered: 2, deficit: 7 }, all)
    assert_equal 8, Chain::ReviewFloor.bound([rows,rows], [:incoming])[:covered]
  end

  def test_shared_and_multistep_fees
    rows = { "a" => [:priced, ["A"]], "b" => [:priced, ["A"]], "c" => [:priced, ["B","C"]] }
    7.times { |i| rows[i] = [:free, []] }
    result = Chain::ReviewFloor.paths([rows])
    assert_equal 9, result[:covered]
    assert_equal 1, result[:minimum]
    rows["d"] = [:priced, ["B"]]
    assert_raises(RuntimeError) { Chain::ReviewFloor.paths([rows]) }
  end
end
