# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "class_objects"

class ClassObjectsTest < Minitest::Test
  def trial(call,late:Set.new,extra:"",child:false,seed:nil)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{call}; end
          def self.factory; ::Item; end
        end
        class Item
          def self.price; 1; end
          def price; "bad"; end
        end
        #{extra}
      SRC
      path = "/runbox/app/app/shop.rb"
      mods = {
        "Object"=>{"methods"=>{}},
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"itself"=>["<Shop>"],
          "methods"=>{"run"=>[path,2,"run"]},"own"=>{"factory"=>[path,3,"factory"],"choose"=>0}},
        "Item"=>{"class"=>true,"objects"=>%w[Item Object],"itself"=>["<Item>"],
          "own"=>{"price"=>[path,6,"price"]},"methods"=>{"price"=>[path,7,"price"]}}
      }
      mods["Sale"] = {"class"=>true,"itself"=>%w[<Sale> <Item>],"own"=>{"price"=>0}} if child
      pins = Chain::FixedContracts.allocate
      def pins.resolve(owner,side,msg,*args,**options)
        [Set["singleton(::Item)"],["choose"]] if owner=="Shop" && side && msg=="choose"
      end
      def pins.invariant(...) = nil
      scan = Chain::ClassObjects.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      inv = {id=>[:untyped,nil]}
      inv["m:::Shop.factory"] = [:typed,seed] if seed
      inv.each_key { |k| graph.add(k,:outside,stop: :call_result) }
      scan.cohort = Set[id]
      model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv))
      model.replay([])[id]
    end
  end

  def test_factory
    assert_equal Set["::Integer"],trial("Shop.factory.price").types
    assert_equal Set["::Integer"],trial("k = Shop.factory; k.price").types
    assert_includes trial("Shop.choose.price").assumptions,:rbs
    assert_includes trial("Shop.factory.price",seed:"singleton(::Item)").products,"m:::Shop.factory"
    assert_nil trial("Shop.factory.price",late:Set[["Item","price"]])
    assert_nil trial("Shop.factory.price",extra:"Object.const_set(:Item, nil)")
    assert_nil trial("Shop.choose.price",child:true)
    assert_nil trial("Shop.factory")
  end
end
