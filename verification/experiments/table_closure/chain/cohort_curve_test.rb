# frozen_string_literal: true

require "minitest/autorun"
require_relative "cohort_curve"

class CohortCurveTest < Minitest::Test
  def test_only_controller_instance_action_results
    controllers = %w[OrdersController ShopMailer].map { |s| { "name" => "::#{s}", "actions" => ["show"] } }
    modules = { "OrdersController" => { "objects" => ["ActionController::Metal"] },
                "ShopMailer" => { "objects" => ["AbstractController::Base"] } }
    assert_equal Set["m:::OrdersController#show"], Chain::CohortCurve.actions(controllers, modules)
  end

  def test_masks_overlap
    sets = [Set[:a, :b, :c], Set[:b, :c], Set[:a, :c]]
    assert_equal [2, 1, 2], Chain::CohortCurve.counts(Set[:a, :c, :external], sets)
  end
end
