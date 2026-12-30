# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "grounded_cycles"

class GroundedCyclesTest < Minitest::Test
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
      scan = Chain::GroundedCycles.new({"modules"=>mods,"constants"=>mods.keys},late).index(dir,nil)
      graph = Chain::Graph.new
      result = "m:::Shop#set"
      gate = "review:storage:#{ID}"
      graph.add(result,:opaque_exit,source:ID)
      graph.add(ID,:tail,source:result)
      graph.add(ID,:before_write,literal:"nil")
      graph.add(ID,:gate,source:gate)
      graph.add(gate,:review,stop: :outside)
      inv = [ID,result].to_h { |k| [k,[:untyped,nil]] }
      model = scan.apply(Chain::ProductBaseline.new([graph,inv.keys,[],[gate],[]],inv))
      refute model.replay([]).key?(ID)
      model.replay(model.prices.select { |_,v| v==:review }.keys)[ID]&.types
    end
  end

  def test_same_event
    assert_nil trial("@price ||= unknown")
    assert_nil trial("@price = @price")
    assert_equal Set["nil","::Integer"],trial("@price ||= 1")
  end

  def cycle(ground:true,internal: :return,stop:false)
    graph = Chain::Graph.new
    first,second = %w[m:::Shop#left m:::Shop#right]
    inv = [first,second].to_h { |k| [k,[:untyped,nil]] }
    graph.add(first,internal,source:second,requires:[:exit_coverage,:fixed_definitions])
    graph.add(second,:return,source:first,requires:[:exit_coverage])
    graph.add(second,:return,literal:"::Integer") if ground
    graph.add(first,:return,stop: :unknown) if stop
    graph.add(first,:gate,source:"fee")
    graph.add("fee",:review,stop: :outside)
    model = Chain::ProductBaseline.new([graph,inv.keys,[],["fee"],[]],inv)
    Dir.mktmpdir do |dir|
      scan = Chain::GroundedCycles.new({"modules"=>{},"constants"=>[]},Set.new).index(dir,nil)
      copy = scan.apply(model)
      assert_empty copy.replay([])
      copy.replay(["fee"])
    end
  end

  def test_induction
    rows = cycle
    assert_equal 2,rows.size
    rows.each_value do |proof|
      assert_equal Set["::Integer"],proof.types
      assert_includes proof.assumptions,:fixed_definitions
      assert_equal Set["fee"],proof.decisions
    end
    assert_empty cycle(ground:false)
    assert_empty cycle(internal: :receiver_evidence)
    assert_empty cycle(stop:true)
  end
end
