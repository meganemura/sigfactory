# frozen_string_literal: true

require "minitest/autorun"
require_relative "demand_paths"

class DemandPathsTest < Minitest::Test
  def test_branch_and_recursive_copy
    model = DemandPaths.new(<<~RUBY)
      class Shop
        def origin
          unknown
        end
        def copy
          origin
        end
        def choice
          flag ? copy : choice
        end
        def use
          copy.price
          choice.tax
        end
      end
    RUBY
    id = "m:::Shop#origin"
    assert_empty model.demands(:direct).fetch(id)
    assert_equal Set["price"], model.demands(:copy).fetch(id)
    assert_equal Set["price", "tax"], model.demands(:all).fetch(id)
    c = Hash.new(0)
    model.audit(c)
    assert_equal 0, c[[true, :all, :gain]]
  end
end
