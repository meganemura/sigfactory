# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "writer_packets"
require_relative "covered_writers"

class CoveredWritersTest < Minitest::Test
  ID = "v:::Shop@price"
  def trial(expr,engine:Chain::CoveredWriters,child:false,macro:"",late:Set.new,hook:0)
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
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"set"=>[path,2,"set"],"cost"=>0}},
        "Other"=>{"class"=>true,"objects"=>child ? %w[Other Shop] : ["Other"],"itself"=>["Module"],
          "methods"=>{"update"=>[path,5,"update"],"set"=>[path,6,"set"]}},
        "Module"=>{"methods"=>{"attr_accessor"=>hook}}
      }
      scan = engine.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      graph.add(ID,:outside,stop: :outside)
      slot = "m:::Shop#set"
      graph.add(slot,:outside,stop: :outside)
      ids = [ID,slot]
      model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |k| [k,[:untyped,nil]] }))
      @coverage,@values = scan.coverage[ID],scan.values_by_field[ID]
      refute model.replay([]).key?(ID)
      model.replay(model.prices.keys - [ID])[ID]&.types
    end
  end

  def test_branches
    result = trial("if flag; @price = missing; else; nil; end")
    assert_equal Set["nil",[:decision,"m:::Shop#set"]],result
    assert_equal :indexed,@coverage
    assert_equal [:bounded],@values
    assert_nil trial("if flag; @price = missing; end; 0")
    assert_equal :indexed,@coverage
    refute_includes @values,:bounded
    assert_nil trial("begin; @price = missing; ensure; return 0; end")
    assert_nil trial("return (@price = missing), 0")
    assert_nil trial("@price = 1",macro:"attr_writer :price")
    assert_equal :writer,@coverage
    assert_nil trial("flag && (@price = missing)",child:true)
  end
end
