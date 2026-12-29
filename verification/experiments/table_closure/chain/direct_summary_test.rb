# frozen_string_literal: true

require "minitest/autorun"
require_relative "direct_summary"

class DirectSummaryTest < Minitest::Test
  def test_coverage_requires_all_sources_and_counts_once
    rows = (1..11).map { |n| [n] }
    rows << [1,1,2] << [1,2]
    assert_equal [11,12,13],Chain::DirectSummary.coverage(rows)
    assert_equal [11,12,13],Chain::DirectSummary.coverage(rows.reverse)
  end

  def test_unresolved_receiver_requires_unique_recorded_app_location
    info = ["/runbox/app/fixture.rb",1,"sell"]
    table = {"Shop"=>{"methods"=>{"sell"=>info}}}
    edge = [:receiver,:call_node,[0,5],"sell",nil,false]
    assert_equal :app_receiver,Chain::DirectSummary.new(table,0).row("x",[edge]).first
    table["Other"] = {"own"=>{"sell"=>0}}
    assert_equal :unknown,Chain::DirectSummary.new(table,0).row("x",[edge]).first
  end

  def test_mixed_routes_stay_unknown
    scan = Chain::DirectSummary.new({},0)
    a = [:expression,:yield_node,[1,5]]
    b = [:expression,:self_node,[6,10]]
    assert_equal :block_result,scan.row("x",[a]).first
    assert_equal :derived_join,scan.row("x",[a,b]).first
    assert_equal :unknown,scan.row("x",[a,[:no_visible_call]]).first
  end
end
