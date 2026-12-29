# frozen_string_literal: true

require "minitest/autorun"
require_relative "trade"

class TradeTest < Minitest::Test
  def test_fallback_structure
    source = <<~RUBY
      class Shop
        def _extract_redirect_to_status(options, response_options)
          if options.is_a?(Hash) && options.key?(:status)
            201
          elsif response_options.key?(:status)
            202
          else
            302
          end
        end
      end
    RUBY
    assert Chain::Trade.fallback?(source)
    refute Chain::Trade.fallback?(source.sub("302", "nil"))
    refute Chain::Trade.fallback?(source.sub("response_options.key?", "options.key?"))
    refute Chain::Trade.fallback?(source + source)
  end

  def test_shared_cost_frontier
    random = Random.new(91)
    40.times do
      costs = 7.times.to_h { |i| [i, [random.rand(8), Set.new([random.rand(4), random.rand(4)])]] }
      choices = costs.except(6)
      plans = Chain::Trade.plans(costs, choices)
      assert_equal 7, plans.size
      plans.each do |n, price, ids|
        exact = choices.keys.combination(n).map do |subset|
          rows = costs.except(*subset).values
          rows.sum(&:first) + rows.map(&:last).reduce(:|).size
        end.min
        assert_equal exact, price
        assert_equal n, ids.size
        refute_includes ids, 6
      end
    end
  end
end
