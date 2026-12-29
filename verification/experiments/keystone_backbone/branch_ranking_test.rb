# frozen_string_literal: true

require "minitest/autorun"
require_relative "branch_ranking"

class BranchRankingTest < Minitest::Test
  def test_pruning_is_an_oracle
    model = BranchRanking.new(<<~RUBY)
      class Shop
        def first(x)
          unknown if x.is_a?(String)
        end
        def second(x)
          x.instance_of?(String) ? 1 : "fallback"
        end
      end
    RUBY
    counts = Hash.new(0)
    model.audit(counts)
    %i[exact subclass nil_only choice].each { |k| assert_equal 1, counts[k] }
    assert_equal 2, counts[:prunable]
    assert_equal 0, counts[:copy_gain]
  end
end
