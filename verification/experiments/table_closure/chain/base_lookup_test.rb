# frozen_string_literal: true

require "minitest/autorun"
require_relative "base_lookup"

class BaseLookupTest < Minitest::Test
  def test_extension_and_singleton_override
    info = ["prices.rb",1,"price"]
    modules = {"Prices"=>{"objects"=>["Prices"],"methods"=>{"price"=>info}},
               "Shop"=>{"itself"=>["<Shop>","Prices"],"own"=>{}}}
    local = Object.new
    def local.local_body(*) = Struct.new(:slice).new("body")
    node = local.local_body
    audit = -> { Chain::BaseLookup.audit(modules,["::Prices",false,"price"],local,node) }
    assert_equal :same,audit.call
    modules["Shop"]["own"]["price"] = ["shop.rb",1,"price"]
    assert_equal :override,audit.call
  end
end
