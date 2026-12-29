# frozen_string_literal: true

require "minitest/autorun"
require_relative "contract_reuse"

class ContractReuseTest < Minitest::Test
  def test_fanout_does_not_create_extra_reviews
    rows = [[0,"a","fee1","cart","price"],[0,"b","fee1","cart","price"],
            [0,"c","fee2","cart","price"],[1,"d","fee1","cart","price"],
            [0,"e","fee3","cart","size"],[0,"f","fee4","order","price"]]
    groups = Chain::ContractReuse.partition(rows)
    assert_equal 4, groups.size
    assert_equal 5, groups.values.sum(&:size)
    assert_equal 2, groups.fetch([0,"cart","price"]).fetch("fee1").size
  end
end
