# frozen_string_literal: true

require "minitest/autorun"
require_relative "rail_source_audit"

class RailSourceAuditTest < Minitest::Test
  def test_initialize_does_not_establish_new
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"initialize"=>["shop.rb",3,"initialize"]}}}
    scan = Chain::RailSourceAudit.new(table,0)
    edge = [:external_constructor,:call_node,[0,8],"new",["::Shop",false,"initialize"],false]
    assert_equal [:constructor,:unknown],scan.dispatch(edge)
    table["Shop"].merge!("itself"=>["<Shop>"],"own"=>{"new"=>["/runbox/app/shop.rb",5,"new"]})
    assert_equal [:constructor,:app],scan.dispatch(edge)
  end
end
