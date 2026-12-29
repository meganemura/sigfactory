# frozen_string_literal: true

require "minitest/autorun"
require_relative "site_ranking"

class SiteRankingTest < Minitest::Test
  def test_upper_bound_requires_uniformity
    model = SiteRanking.new(<<~RUBY)
      class Shop
        def label(flag, value)
          flag ? "new" : value
        end
        def optional(flag)
          unknown if flag
        end
        def mixed(flag)
          flag ? 1 : "new"
        end
      end
    RUBY
    f = model.models(:none, wide: true)
    both = model.models(:returns, wide: true)
    alone = model.models(:returns, forward: false, wide: true)
    ["m:::Shop#label", "p:::Shop#label(value)"].each do |id|
      assert_includes f[id], :other1
      assert_equal ["::String"], both[id]
      assert_equal both[id], alone[id]
      assert_equal f[id], model.models(:returns, wide: true, skip: :multiple)[id]
    end
    assert_empty both.fetch("m:::Shop#mixed")
    assert_equal ["nil"], both.fetch("m:::Shop#optional")
    [:nil, :opaque].each do |skip|
      assert_operator model.models(:returns, skip: skip).fetch("m:::Shop#optional").size, :>, 1
    end
  end

  def test_parameter_joint_and_distinct_site
    model = SiteRanking.new(<<~RUBY)
      class Shop
        def accept(x)
          x.tick
          x.tick
        end
        def amount
          3
        end
        def send_both(y)
          accept(amount)
          accept(y)
        end
      end
    RUBY
    id = "p:::Shop#accept(x)"
    assert_operator model.models(:none)[id].size, :>, 1
    assert_operator model.models(:parameters, forward: false)[id].size, :>, 1
    assert_equal ["::Integer"], model.models(:parameters, wide: true)[id]
    assert_equal 1, model.models(:methods).keys.count(id)
    assert_includes model.models(:methods, wide: true)[id], :other2
  end
end
