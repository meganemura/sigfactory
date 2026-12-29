# frozen_string_literal: true

require "minitest/autorun"
require_relative "unit_ceiling"

class UnitCeilingTest < Minitest::Test
  def test_shared_set_and_overlaps
    assert_equal [0,1,1,3],Chain::UnitCeiling.costs({Set[:a]=>2,Set[:b,:c]=>1})
    assert_raises(RuntimeError) { Chain::UnitCeiling.costs({Set[:a]=>1,Set[:a,:b]=>1}) }
  end

  def test_fields_stay_individual
    assert_equal "v:field",Chain::UnitCeiling.unit("v:field",:owner,{},Set.new)
    assert_equal [2589,1345],Chain::UnitCeiling.curve([1]*1734,[0],2200,4)
  end
end
