# frozen_string_literal: true

require "minitest/autorun"
require_relative "lookup_limits"
require_relative "owner_returns"

class LookupLimitsTest < Minitest::Test
  def test_distinct_owners_even_at_one_generated_line
    names = %w[price sell buy total absent].to_set
    rows = { "Shop" => { "methods" => names.to_a.take(4).to_h { |name| [name,["shop.rb",1,name]] } },
             "Market" => { "own" => { "sell" => ["shop.rb",1,"sell"], "buy" => ["shop.rb",2,"buy"],
                                       "total" => ["shop.rb",1,"aliased"] } } }
    assert_equal %i[single same_line distinct opaque absent],Chain::LookupLimits.index(rows,names).values
  end

  def test_missing_return_declaration_on_another_owner
    index = Chain::SignedInputs.new
    index.read(RBS::Parser.parse_signature("class Shop\n def price: () -> Integer\nend\n").last)
    modules = { "Shop" => { "methods" => { "price" => ["shop.rb",1,"price"] } },
                "Market" => { "methods" => { "price" => nil } } }
    names = Set["price"]
    assert_equal :some_signed, Chain::OwnerReturns.classify(modules,names,index)["price"]
    index.read(RBS::Parser.parse_signature("class Market\n def price: () -> String\nend\n").last)
    assert_equal :all_signed, Chain::OwnerReturns.classify(modules,names,index)["price"]
  end
end
