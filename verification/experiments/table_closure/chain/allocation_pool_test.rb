# frozen_string_literal: true

require "minitest/autorun"
require_relative "allocation_pool"

class AllocationPoolTest < Minitest::Test
  def test_dynamic_classes_do_not_close_the_pool
    pool = Chain::AllocationPool.new
    pool.visit(Prism.parse("::Shop.new; Branch.allocate; obj.new; []; eval(code); def method_missing(name); end").value)
    assert_equal Set["Shop","Branch","Array"], pool.classes
    %i[dynamic_class eval method_missing external_input].each { |kind| assert_includes pool.unknown,kind }
  end

  def test_two_allocations_one_visible_owner_does_not_eliminate_unknown
    pool = Chain::AllocationPool.new
    pool.visit(Prism.parse("Shop.new; Branch.new").value)
    modules = %w[Shop Branch].to_h { |k| [k,{ "objects" => [k,"Base"], "methods" => {} }] }
    modules["Base"] = { "methods" => { "sell" => ["shop.rb",2,"sell"] } }
    assert_equal 1,pool.candidates(modules,"sell").size
    refute_empty pool.unknown
  end
end
