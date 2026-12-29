# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_hosts"

class CallbackHostsTest < Minitest::Test
  def test_override_and_missing_chain
    scan = Chain::CallbackHosts.new
    call = Prism.parse("price { 1 }").value.statements.body.first
    scan.instance_variable_set(:@owners,{call => ["::Shop",false,"total"]})
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"price"=>["/app/shop.rb",1,"price"]}},
             "Cart"=>{"objects"=>["Cart","Shop"],"methods"=>{}}}
    assert_equal :app,scan.hosts(table,call).first
    table["Cart"]["methods"]["price"] = ["/app/cart.rb",2,"price"]
    assert_equal [:multiple],scan.hosts(table,call)
    table["Cart"].delete("methods")
    assert_equal [:gap],scan.hosts(table,call)
  end
end
