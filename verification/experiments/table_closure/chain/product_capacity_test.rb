# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_capacity"

class ProductCapacityTest < Minitest::Test
  def test_alternatives_shared_fees_and_zero_cost
    families = [[],[Set.new],[Set[:a,:b],Set[:a,:c]],[Set[:a]],[Set[:d,:b]]]
    0.upto(4) do |budget|
      bound = Chain::ProductCapacity.bound(families,budget: budget)
      actual = %i[a b c d].combination(budget).map do |paid|
        families.count { |paths| paths.any? { |p| p.subset?(paid.to_set) } }
      end.max
      assert_equal 3,bound[:mandatory]
      assert_operator actual,:<=,bound[:ceiling]
    end
  end

  def test_one_coverage_charge_per_method
    ids = %w[p:::Shop#buy(a) p:::Shop#buy(b) p:::Shop#self.buy(a)]
    g = Chain::Graph.new
    ids.each { |id| g.add(id,:pass,stop: :no_visible_call) }
    app = Chain::ProductBaseline.new([g,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
    relaxed,count,fees = Chain::ProductCapacity.entries(app)
    assert_equal [3,2],[count,fees]
    assert_equal 2,Chain::ProductCapacity.report([relaxed],budget: 2)[:ceiling]
    assert_empty app.replay([])
    assert_equal 3,app.prices.size
  end
end
