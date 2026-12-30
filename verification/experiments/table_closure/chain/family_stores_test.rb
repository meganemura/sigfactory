# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "family_stores"

class FamilyStoresTest < Minitest::Test
  ID = "v:::Shop@price"
  def trial(expr,child:false,macro:"",late:Set.new,hook:0)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb",<<~SRC)
        class Shop
          def set; #{expr}; end
        end
        class Other
          def update; @price = 'sale'; end
          #{macro}
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      mods = {
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"set"=>[path,2,"set"]}},
        "Other"=>{"class"=>true,"objects"=>child ? %w[Other Shop] : ["Other"],"itself"=>["Module"],
          "methods"=>{"update"=>[path,5,"update"]}},
        "Module"=>{"methods"=>{"attr_accessor"=>hook}}
      }
      scan = Chain::FamilyStores.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :outside)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      refute model.replay([]).key?(ID)
      model.replay(model.prices.select { |_,v| v==:review }.keys)[ID]&.types
    end
  end

  def test_partition
    assert_equal Set["nil","::Integer"],trial("@price = 1")
    assert_equal Set["nil","::Integer","::String"],trial("@price = 1",child:true)
    assert_equal Set["nil","::Integer","false"],trial("@price = flag ? 1 : false")
    assert_nil trial("@price = 1; @price = unknown")
    assert_nil trial("@price = 1",late:Set[["Shop","set"]])
    assert_nil trial("run { @price = 1 }")
  end

  def test_macro
    group = "NAMES = %i[price]; attr_accessor *NAMES"
    assert_equal Set["nil","::Integer"],trial("@price = 1",macro:group)
    assert_nil trial("@price = 1",macro:group,child:true)
    assert_nil trial("@price = 1",macro:group,hook:["/x",1,"attr_accessor"])
    assert_nil trial("@price = 1",macro:"instance_variable_set(key, 1)")
  end
end
