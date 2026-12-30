# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "writer_packets"
require_relative "host_writers"

class HostWritersTest < Minitest::Test
  ID = "v:::Shop@price"
  def trial(expr,engine:Chain::HostWriters,child:false,macro:"",late:Set.new,hook:0)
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
      model = scan.apply(Chain::ProductBaseline.new([graph,[ID],[],[],[]],{ID=>[:untyped,nil]}))
      refute model.replay([]).key?(ID)
      model.replay(model.prices.select { |_,v| %i[review external].include?(v) }.keys)[ID]&.types
    end
  end

  def test_host
    assert_equal Set["nil","::Integer"],trial("@price = 1")
    assert_nil trial("@price = 1",child:true)
    assert_nil trial("@price = 1",late:Set[["Shop","set"]])
    assert_nil trial("@price = 1",macro:"attr_writer :price")
  end

  def test_provider
    values = trial("@price = cost(1); nil")
    assert_includes values,"nil"
    assert values.any? { |t| Array===t && t.last.start_with?("external:") }
    assert_nil trial("@price = missing(1); nil")
  end
end
