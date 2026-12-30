# frozen_string_literal: true

require "minitest/autorun"
require_relative "constant_entries"

class ConstantEntriesTest < Minitest::Test
  def trial(code,late:Set.new)
    tree = Prism.parse("class Shop\n def buy(x); end\n def run; #{code}; end\nend")
    mods = {"Object"=>{"methods"=>{}},"Class"=>{"methods"=>{"new"=>0}}}
    %w[Shop Other].each do |name|
      mods[name]={"class"=>true,"objects"=>[name,"Object"],"itself"=>["<#{name}>","Class"],"own"=>{},
        "methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}}
    end
    scan = Chain::ConstantEntries.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[4,"/shop.rb",0]],nil)
    id = "p:::Shop#buy(x)"
    g = Chain::Graph.new
    g.add(id,:outside,stop: :outside)
    m = scan.apply(Chain::ProductBaseline.new([g,[id],[],[],[]],{id=>[:untyped,nil]}))
    fees = m.prices.select { |_,k| k==:review }.keys
    assert_empty m.replay([])
    m.replay(fees)[id]&.types
  end

  def test_host
    assert_equal Set["::Integer"],trial("Shop.new.buy(1); Other.new.buy(false)")
    assert_equal Set["::Integer"],trial("s = Shop.new; s.buy(1)")
    assert_equal Set["::Integer","false"],trial("Shop.new.buy(1); s = flag ? Shop.new : Other.new; s.buy(false)")
    assert_nil trial("Shop.new.buy(1); s = flag ? Shop.new : unknown; s.buy(false)")
    assert_nil trial("Shop.new.buy(1)",late:Set[["Class","new"]])
  end
end
