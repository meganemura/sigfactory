# frozen_string_literal: true

require "minitest/autorun"
require_relative "allocation_reach"

class AllocationReachTest < Minitest::Test
  def test_conditional_modes
    base = "ActiveRecord::Inheritance::ClassMethods"
    persistence = "ActiveRecord::Persistence::ClassMethods"
    modules = {
      "Shop" => { "class" => true, "objects" => ["Shop", "ActiveRecord::Base"],
                  "itself" => ["<Shop>", base, persistence], "own" => { "new" => 0 } },
      base => { "methods" => { "new" => [] } },
      persistence => { "methods" => { "create!" => [] } }
    }
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def make
          @item = Shop.new
        end
        def forward
          make
        end
        def save
          Shop.create!(open: true)
        end
        def batch
          Shop.create!([])
        end
        def import(data)
          Shop.create!(data)
        end
      end
    RUBY
    result = Chain::AllocationReach.measure(tree, modules, {})
    assert_equal [1, 2, 3], result.values.map { _1[:sites] }
    assert_equal 1, result[:new][:downstream]
    assert_equal({ "m" => 2, "v" => 1 }, result[:new][:extra])
    modules["Shop"]["own"]["create!"] = []
    assert_equal 1, Chain::AllocationReach.measure(tree, modules, {})[:assume_scalar][:sites]
  end
end
