# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "writer_packets"
require_relative "structured_stores"

class WriterPacketsTest < Minitest::Test
  ID = "v:::Shop@price"
  def trial(expr,engine:Chain::WriterPackets,child:false,macro:"",late:Set.new,hook:0)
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
        "Array"=>{"objects"=>["Array"],"methods"=>{"freeze"=>0}},
        "Hash"=>{"objects"=>["Hash"],"methods"=>{"freeze"=>0}},
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"set"=>[path,2,"set"]}},
        "Other"=>{"class"=>true,"objects"=>child ? %w[Other Shop] : ["Other"],"itself"=>["Module"],
          "methods"=>{"update"=>[path,5,"update"]}},
        "Module"=>{"methods"=>{"attr_accessor"=>hook}}
      }
      scan = engine.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :outside)
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      refute model.replay([]).key?(ID)
      model.replay(model.prices.select { |_,v| v==:review }.keys)[ID]&.types
    end
  end

  def test_structured
    run = ->(expr,late=Set.new) { trial(expr,engine:Chain::StructuredStores,late:late) }
    assert_equal Set["nil","::Array[::Integer | ::String]"],run.call("@price=[1,*[\"a\"]].freeze")
    assert_equal Set["nil","::Hash[::Symbol, ::Integer]"],run.call("@price={x:1}.freeze")
    assert_nil run.call("@price=[1]")
    assert_nil run.call("@price=[1].freeze",Set[["Array","freeze"]])
    assert_nil run.call("@price=[*other].freeze")
    assert_nil run.call("@price=[[1]].freeze")
    assert_equal Set["nil","::Integer"],run.call("x,*,@price,y=[0,*[1]]")
    assert_nil run.call("x,*,@price=[0,*other]")
  end

  def test_parallel
    assert_equal Set["nil","::Integer"],trial("@price, @tax = 1, 'tax'")
    assert_equal Set["nil"],trial("@tax, @price = [1]")
    assert_nil trial("@price, @tax = *outside")
    assert_nil trial("@price, @tax = 1, 2; @price=outside")
    assert_nil trial("@price, @tax = 1, 2",late:Set[["Shop","set"]])
  end

  def test_shared_method_requires_independent_reviews
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def set; @price,@tax=1,'tax'; end\nend")
      methods = {"set"=>["/runbox/app/app/shop.rb",2,"set"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::WriterPackets.new({"modules"=>mods,"constants"=>["Shop"]},Set.new).index(root,nil)
      ids = [ID,"v:::Shop@tax"]
      graph = Chain::Graph.new
      ids.each { |id| graph.add(id,:outside,stop: :outside) }
      model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] }))
      assert_equal 1,scan.packets.size
      assert_empty model.replay([])
      %w[::Integer ::String].each_with_index do |type,i|
        out = model.replay(["review:storage:#{ids[i]}"])
        assert_equal [ids[i]],out.keys
        assert_equal Set["nil",type],out.fetch(ids[i]).types
      end
    end
  end
end
