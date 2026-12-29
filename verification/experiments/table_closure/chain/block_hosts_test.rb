# frozen_string_literal: true

require "minitest/autorun"
require_relative "block_hosts"

class BlockHostsTest < Minitest::Test
  def test_inherited_call_can_hit_an_override
    table = {
      "Shop"=>{"objects"=>["Shop"],"methods"=>{"sell"=>["shop.rb",1,"sell"]}},
      "Market"=>{"objects"=>["Market","Shop"],"methods"=>{}}
    }
    call = Prism.parse("sell { 1 }").value.statements.body.first
    scan = Chain::BlockHosts.new
    id = "m:::Shop#run"
    assert_equal ["::Shop",false,"sell"],scan.resolve(table,id,call)[1]
    table["Market"]["methods"]["sell"] = ["market.rb",2,"sell"]
    assert_equal [:multiple],scan.resolve(table,id,call)
    table["Market"].delete("methods")
    assert_equal [:gap],scan.resolve(table,id,call)
  end
end
