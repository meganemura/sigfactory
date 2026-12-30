# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "singleton_paths"

class SingletonPathsTest < Minitest::Test
  def trial(expr,late:Set.new,extra:"")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      path = "/runbox/app/app/shop.rb"
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
        end
        class Base
          def self.make; new; end
        end
        class Item < Base
          def self.make; super; end
        end
        #{extra}
      SRC
      mods = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Object"=>{"class"=>true,"methods"=>{}},
        "Class"=>{"methods"=>{"new"=>0}},
        "Base"=>{"class"=>true,"itself"=>%w[<Base> Class],"own"=>{"make"=>[path,5,"make"]}},
        "Item"=>{"class"=>true,"itself"=>%w[<Item> <Base> Class],"own"=>{"make"=>[path,8,"make"]}}
      }
      scan = Chain::SingletonPaths.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,nil)
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      g = Chain::Graph.new
      g.add(id,:outside,stop: :call_result)
      m = scan.apply(Chain::ProductBaseline.new([g,[id],[],[],[]],{id=>[:untyped,nil]}))
      m.replay([])[id]&.types
    end
  end

  def test_origin
    assert_equal Set["::Item"],trial("Item.make")
    assert_equal Set["::Base","::Item"],trial("k=flag ? Item : Base; k.make")
    assert_nil trial("k=flag ? Item : unknown; k.make")
    assert_nil trial("Item.make",late:Set[["Base","make"]])
    assert_nil trial("Item.make",extra:"Shop.const_set(:Item,nil)")
  end
end
