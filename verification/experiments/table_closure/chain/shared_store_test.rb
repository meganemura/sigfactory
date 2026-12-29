# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_store"

class SharedStoreTest < Minitest::Test
  def test_exit_and_store_requirements
    {"@price = quote"=>:candidate,"return nil if free?; @price = quote"=>:control,
     "@price = nil; @price = quote"=>:multiple_writes}.each do |body,state|
      scan = Chain::AssignmentOverlap.new
      scan.scan(Prism.parse("class Shop; def price; #{body}; end; end").value)
      assert_equal({state=>1},Chain::SharedStore.audit(scan,Set["m:::Shop#price","v:::Shop@price"]))
    end
  end
end
