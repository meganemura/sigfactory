# frozen_string_literal: true

require "minitest/autorun"
require_relative "deferred_actuals"

class DeferredActualsTest < Minitest::Test
  def infer(body,late = Set.new)
    methods = %w[take run price].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    tree = Prism.parse("class Shop\n def take(x); x; end\n def run(y); #{body}; end\n def price; unknown; end\nend")
    assert tree.success?
    scan = Chain::DeferredActuals.new(table,late)
    graph = Chain::Graph.new
    id = "p:::Shop#take(x)"
    graph.add(id,:pass,stop: :parameter_shape)
    graph.add("p:::Shop#run(y)",:pass,stop: :outside)
    graph.add("m:::Shop#price",:return,stop: :outside)
    result = scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil).first
    assert_nil scan.facts[id]
    return yield(result,id) if block_given?
    result.rows[id].first.source
  end

  def test_all_calls
    assert_equal "p:::Shop#run(y)",infer("v = y; take(v); take(y)")
    assert_equal "m:::Shop#price",infer("take(price); take(self.price)")
    assert_nil infer("take(y); take(unknown)")
    assert_nil infer("take(price)",Set[["Shop","price"]])
    assert_nil infer("take(y)",Set[["Shop","take"]])
  end

  def test_multiple_inputs
    y = "p:::Shop#run(y)"
    price = "m:::Shop#price"
    infer("take(y); take(price); take(y)") do |graph,id|
      assert_equal Set[y,price],graph.rows[id].map(&:source).to_set
      assert_nil graph.close({y=>"::Integer"})[id]
      assert_nil graph.close({y=>"::Integer",price=>"::String"})[id]
      assert_equal "::Integer",graph.close({y=>"::Integer",price=>"::Integer"})[id].type
    end
    infer("take(y); take(1)") do |graph,id|
      assert_nil graph.close({y=>"::String"})[id]
      assert_equal "::Integer",graph.close({y=>"::Integer"})[id].type
    end
    assert_nil infer("take(y); take(price); take(unknown)")
  end

  def test_branch_actuals
    y = "p:::Shop#run(y)"
    price = "m:::Shop#price"
    infer("take(flag ? self.price : y)") do |graph,id|
      assert_equal Set[y,price],graph.rows[id].map(&:source).to_set
      assert_nil graph.close({y=>"::String"})[id]
      assert_equal "::String",graph.close({y=>"::String",price=>"::String"})[id].type
    end
    infer("v = case flag; when 1 then y; end; take(v)") do |graph,id|
      assert_equal Set[y,"nil"],graph.rows[id].map { |e| e.source || e.literal }.to_set
    end
    assert_nil infer("take(flag ? y : unknown)")
    assert_nil infer("take(flag ? y : price)",Set[["Shop","price"]])
    assert_nil infer("take(flag ? y : [external])")
  end

  def test_initialized_field
    methods = %w[initialize take run].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    transfer = lambda do |init,extra = "",late = Set.new|
      tree = Prism.parse("class Shop\n def initialize; #{init}; end\n def take(x); x; end\n def run; take(@cost); end\n #{extra}\nend")
      assert tree.success?
      scan = Chain::DeferredActuals.new(table,late)
      graph = Chain::Graph.new
      id = "p:::Shop#take(x)"
      graph.add(id,:pass,stop: :parameter_shape)
      graph.add("v:::Shop@cost",:write,stop: :complex_store)
      scan.apply([graph],tree.value,[[7,"/shop.rb",0]],nil).first.rows[id].first
    end
    edge = transfer.call("@cost = external")
    assert_equal "v:::Shop@cost",edge.source
    assert_includes edge.requires,:after_initialization
    assert_includes edge.requires,:all_stores
    assert_nil transfer.call("@cost = external if flag").source
    assert_nil transfer.call("@cost = external","attr_writer :cost").source
    assert_nil transfer.call("@cost = external","def reset; @cost = nil; end").source
    assert_nil transfer.call("@cost = external","",Set[["Shop","initialize"]]).source
  end

  def test_defaults_and_exception_regions
    methods = %w[take run].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    run = lambda do |definition|
      tree = Prism.parse("class Shop\n def take(x); x; end\n def run#{definition}; end\nend")
      assert tree.success?
      graph = Chain::Graph.new
      id = "p:::Shop#take(x)"
      graph.add(id,:pass,stop: :parameter_shape)
      scan = Chain::DeferredActuals.new(table,Set.new)
      scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil)
      [scan.facts[id],scan.extra_contexts]
    end
    assert_equal Set["::Integer"],run.call("(y = take(1)); y").first
    assert_equal Set["::Integer"],run.call("; work; rescue; take(1); ensure; self.take(2)").first
    assert_nil run.call("; work; rescue => e; take(e)").first
    assert_nil run.call("; work; rescue; unknown { take(1) }").first
    assert_empty run.call("(y = take(1)); binding").last
  end

  def test_boolean_join_requires_complete_actuals
    methods = %w[take run].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    run = lambda do |extra|
      tree = Prism.parse("class Shop\n def take(x: true); x; end\n def run; take; take(x: false); #{extra}; end\nend")
      assert tree.success?
      graph = Chain::Graph.new
      id = "p:::Shop#take(x)"
      graph.add(id,:pass,stop: :parameter_shape)
      scan = Chain::DeferredActuals.new(table,Set.new)
      scan.apply([graph],tree.value,[[6,"/shop.rb",0]],nil).first.close[id]
    end
    answer = run.call("")
    assert_equal "bool",answer.type
    assert_includes answer.requires,:all_calls
    assert_nil run.call("take(x: nil)")
    assert_nil run.call("take(x: unknown)")
    assert_nil run.call("take(x: 0)")
  end

  def test_exception_exit_join
    run = lambda do |body|
      tree = Prism.parse("class Shop; def run; #{body}; end; end")
      assert tree.success?
      graph = Chain::Graph.new
      id = "m:::Shop#run"
      graph.add(id,:return,stop: :receiver)
      scan = Chain::DeferredActuals.new({"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true}}},Set.new)
      scan.apply([graph],tree.value,[[2,"/shop.rb",0]],nil).first.close[id]&.type
    end
    assert_equal "bool",run.call("true; rescue; false")
    assert_equal "bool",run.call("work; rescue; false; else; true")
    assert_nil run.call("return nil if flag; true; rescue; false")
    assert_nil run.call("true; rescue ArgumentError; false; rescue; unknown")
    assert_nil run.call("true; rescue; false; ensure; return nil")
    assert_nil run.call("x = true; x; rescue; x")
  end

  def test_mixed_dispatch_only
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    run = lambda do |other,late = Set.new|
      table = {"constants"=>["Shop"],"modules"=>{
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"take"=>["/runbox/app/shop.rb",2,"take"]}},
        "Array"=>{"class"=>true,"objects"=>["Array"],"methods"=>{"size"=>0}},
        "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"size"=>0}}}}
      tree = Prism.parse("class Shop\n def take(x); x.size; end\n def run; take([]); take(#{other}); end\nend")
      assert tree.success?
      graph = Chain::Graph.new
      graph.add("p:::Shop#take(x)",:pass,stop: :parameter_shape)
      graph.add("m:::Shop#take",:return,stop: :receiver)
      scan = Chain::DeferredActuals.new(table,late)
      result = scan.apply([graph],tree.value,[[5,"/shop.rb",0]],core).first.close
      assert_nil scan.facts["p:::Shop#take(x)"]
      result["m:::Shop#take"]&.type
    end
    assert_equal "::Integer",run.call('"abc"')
    assert_nil run.call("external")
    assert_nil run.call("nil")
    assert_nil run.call('"abc"',Set[["String","size"]])
  end

  def test_verified_module_callers
    run = lambda do |body,late = Set.new|
      table = {"constants"=>%w[Shop Sales],"modules"=>{
        "Shop"=>{"class"=>true,"objects"=>["Shop","Sales"],"itself"=>["<Shop>","Class"],"own"=>{},
          "methods"=>{"take"=>["/runbox/app/shop.rb",5,"take"]}},
        "Sales"=>{"class"=>false,"methods"=>{"submit"=>["/runbox/app/shop.rb",2,"submit"]}},
        "Class"=>{"methods"=>{"new"=>0}}}}
      tree = Prism.parse("module Sales\n def submit; take(1); end\nend\nclass Shop\n def take(x); x; end\n def run; #{body}; end\nend")
      assert tree.success?
      graph = Chain::Graph.new
      id = "p:::Shop#take(x)"
      graph.add(id,:pass,stop: :parameter_shape)
      scan = Chain::DeferredActuals.new(table,late)
      scan.apply([graph],tree.value,[[8,"/shop.rb",0]],nil)
      assert_equal Set["::Integer"],scan.facts[id] if scan.module_checks&.[](id) == :verified
      scan.module_checks&.[](id)
    end
    assert_equal :verified,run.call("Shop.new.submit")
    assert_equal :absent,run.call("nil")
    assert_equal :caller,run.call("Shop.new.submit; unknown.submit")
    assert_equal :route,run.call("Shop.new.submit",Set[["Sales","submit"]])
  end
end
