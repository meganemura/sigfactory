# frozen_string_literal: true

require "minitest/autorun"
require_relative "bundled_sites"

class BundledSitesTest < Minitest::Test
  def check(code,late = Set.new)
    mods = {"Shop"=>{"objects"=>["Shop","Prices"],"methods"=>{}},
      "Prices"=>{"methods"=>{"price"=>["prices.rb",1,"price"]}}}
    scan = Chain::NominalSeeds.new({"modules"=>mods,"constants"=>[]},late)
    tree = Prism.parse("class Shop; def total; #{code}; end; end")
    Chain::BundledSites.new(tree,scan).evidence('external:[["::Prices",false,"price"],null]')
  end

  def test_witness
    assert_equal [:nullary,2,2,0,0],check("price + self.price()")
    assert_equal :unknown,check("other.price").first
    assert_equal :unknown,check("price",Set[["Shop","price"]]).first
  end

  def test_veto
    assert_equal [:mixed,2,1,1,0],check("price; other.price(*args)")
    assert_equal [:mixed,2,2,0,1],check("price; price { 1 }")
    assert_equal :mixed,check("price(&fn)").first
  end
end
