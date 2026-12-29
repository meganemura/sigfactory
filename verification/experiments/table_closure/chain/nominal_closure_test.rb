# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "nominal_closure"

class NominalClosureTest < Minitest::Test
  def run_shop(expr)
    source = "class Shop\n def start; middle; end\n def middle; #{expr}; end\n def price; 1; end\nend"
    tree = Prism.parse(source).value
    methods = %w[start middle price].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    scan = Chain::NominalClosure.new(table,Set.new)
    graph = Chain::Graph.new
    %w[start middle].each { |name| graph.add("m:::Shop##{name}",:return,stop: :control_flow) }
    graph.add("m:::Shop#price",:return,literal: "::Integer")
    scan.apply([graph],tree,[[6,"/shop.rb",0]],nil)
    scan.facts["m:::Shop#start"]
  end

  def test_shared_class_object
    shop = {"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class"],"own"=>{},
      "methods"=>{"middle"=>["/runbox/app/shop.rb",2,"middle"]}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>shop,"Class"=>{"methods"=>{"new"=>0}}}}
    run = lambda do |expr,late = Set.new|
      tree = Prism.parse("class Shop\n def middle; #{expr}; end\n def start; middle.new; end\n def other; middle.new; end\nend").value
      scan = Chain::NominalClosure.new(table,late)
      graph = Chain::Graph.new
      %w[start middle other].each { |name| graph.add("m:::Shop##{name}",:return,stop: :receiver) }
      result = scan.apply([graph],tree,[[6,"/shop.rb",0]],nil).first.close
      assert_nil result["m:::Shop#middle"]
      %w[start other].map { |name| result["m:::Shop##{name}"]&.type }
    end
    assert_equal ["::Shop","::Shop"],run.call("Shop")
    assert_equal [nil,nil],run.call("ok ? Shop : external")
    assert_equal [nil,nil],run.call("Shop",Set[["Shop","new"]])
  end

  def test_generated_reader

    shop = {"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Module"],
      "own"=>{},"methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>shop,"Module"=>{"methods"=>{"attr_reader"=>0}}}}
    run = lambda do |expr,late = Set.new,standard = true|
      tree = Prism.parse("class Shop\n attr_reader :price\n def run; #{expr}; end\nend").value
      scan = Chain::NominalClosure.new(table,late)
      scan.standard_reader_at_load = standard
      graph = Chain::Graph.new
      graph.add("v:::Shop@price",:write,literal: "::Integer")
      graph.add("m:::Shop#run",:return,stop: :receiver)
      scan.apply([graph],tree,[[5,"/shop.rb",0]],nil).first.close["m:::Shop#run"]
    end
    assert_nil run.call("price",Set.new,false)
    result = run.call("price")
    assert_equal "::Integer",result.type
    assert_includes result.requires,:after_initialization
    assert_nil run.call("price(1)")
    assert_nil run.call("price",Set[["Shop","price"]])
    shop["methods"]["price"][1] = 3
    assert_nil run.call("price")
    shop["methods"]["price"][1] = 2
    shop["own"]["attr_reader"] = ["custom",1,"attr_reader"]
    assert_nil run.call("price")
  end

  def test_nested_gem_exits
    Dir.mktmpdir do |dir|
      relative = "ruby/3.4.0/gems/shop-1/lib"
      FileUtils.mkdir_p("#{dir}/#{relative}")
      File.write("#{dir}/#{relative}/shop.rb",<<~SRC)
        class Shop
          def item; price; end
          def price; 2; end
          def count; "abc".size; end
          def cycle; cycle; end
          def mixed; ok ? price : unknown; end
        end
      SRC
      methods = %w[item price count cycle mixed].each_with_index.to_h do |name,i|
        [name,["/runbox/gems/#{relative}/shop.rb",i+2,name]]
      end
      table = {"constants"=>["Shop"],"modules"=>{
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods},
        "String"=>{"objects"=>["String"],"methods"=>{"size"=>0}}}}
      core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT,gems: dir,pins: Set["shop-1"])
      run = lambda do |expr,late = Set.new|
        tree = Prism.parse("class Shop; def run; #{expr}; end; end").value
        scan = Chain::NominalClosure.new(table,late)
        graph = Chain::Graph.new
        id = "m:::Shop#run"
        graph.add(id,:return,stop: :external_call)
        scan.apply([graph,[],Set.new],tree,[[2,"/shop.rb",0]],core)
        [scan.derived[id],scan.contracts.fetch(id,[]).size]
      end
      assert_equal ["::Integer",0],run.call("item")
      assert_equal ["::Integer",1],run.call("count")
      assert_equal [nil,0],run.call("item",Set[["Shop","price"]])
      assert_equal [nil,0],run.call("cycle")
      assert_equal [nil,0],run.call("mixed")
    end
  end

  def test_shared_gem_receiver

    info = ["/runbox/gems/ruby/3.4.0/gems/shop-1/lib/shop.rb",2,"item"]
    table = {"constants"=>["Shop"],"modules"=>{
      "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"item"=>info}},
      "String"=>{"objects"=>["String"],"methods"=>{"size"=>0,"empty?"=>0}}}}
    tree = Prism.parse("class Shop; def count; item.size; end; def blank; item.empty?; end; end").value
    token = "external:" + JSON.generate([["::Shop",false,"item"],nil])
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    def core.gem_contract(*) = ["::String",[["Shop",false,"item","() -> ::String"]]]
    run = lambda do |late,rbs|
      scan = Chain::NominalClosure.new(table,late)
      graph = Chain::Graph.new
      graph.add(token,:contract,stop: :outside)
      %w[count blank].each { |m| graph.add("m:::Shop##{m}",:return,stop: :receiver) }
      scan.apply([graph,[],Set[token]],tree,[[2,"/shop.rb",0]],rbs)
      scan
    end
    scan = run.call(Set.new,core)
    assert_equal 2,scan.shared_uses[token].size
    assert_equal "::Integer",scan.derived["m:::Shop#count"]
    assert_equal "bool",scan.derived["m:::Shop#blank"]
    assert_equal 2,scan.contracts["m:::Shop#count"].size
    assert_empty run.call(Set[["Shop","item"]],core).derived
    def core.gem_contract(*) = :unverified_path
    assert_empty run.call(Set.new,core).derived
  end

  def test_symbolic_reader_dependency
    shop = {"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Module"],
      "own"=>{},"methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>shop,"Module"=>{"methods"=>{"attr_reader"=>0}}}}
    tree = Prism.parse("class Shop\n attr_reader :price\nend").value
    token = "external:" + JSON.generate([["::Shop",false,"price"],nil])
    field = "v:::Shop@price"
    graph = Chain::Graph.new
    graph.add(field,:write,stop: :outside)
    graph.add(token,:contract,stop: :outside)
    [Set.new,Set[["Shop","price"]]].each do |late|
      scan = Chain::NominalClosure.new(table,late)
      row = scan.apply([graph,[field],Set[token]],tree,[[4,"/shop.rb",0]],nil)
      trial = scan.reader_trial(row).first
      assert_nil trial.close[token]
      assert_nil row.first.close({field => "::Integer"})[token]
      answer = trial.close({field => "::Integer"})[token]
      if late.empty?
        assert_equal Set[field],answer.decisions
        assert_includes answer.requires,:standard_reader_at_load
      else
        assert_nil answer
      end
    end
  end

  def test_implicit_class_constructor
    tree = Prism.parse("class Shop; def self.build; new(1); end; end").value
    shop = {"class"=>true,"itself"=>["<Shop>","Class"],"own"=>{}}
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>shop,"Class"=>{"methods"=>{"new"=>0}}}}
    id = "m:::Shop.build"
    build = lambda do |late|
      graph = Chain::Graph.new
      graph.add(id,:return,stop: :control_flow)
      scan = Chain::NominalClosure.new(table,late)
      scan.apply([graph],tree,[[2,"/shop.rb",0]],nil)
      scan.derived[id]
    end
    assert_equal "::Shop",build.call(Set.new)
    assert_nil build.call(Set[["Shop","new"]])
    shop["own"]["new"] = ["custom",1,"new"]
    assert_nil build.call(Set.new)
  end

  def test_container_return_for_dispatch_only
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    table = {"constants"=>["Shop"],"modules"=>{
      "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"items"=>["/runbox/app/shop.rb",2,"items"]}},
      "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0,"first"=>0}},
      "Hash"=>{"objects"=>["Hash"],"methods"=>{"size"=>0}}}}
    run = lambda do |body,expr,late = Set.new|
      tree = Prism.parse("class Shop\n def items; #{body}; end\n def run; #{expr}; end\nend").value
      scan = Chain::NominalClosure.new(table,late)
      graph = Chain::Graph.new
      %w[items run].each { |m| graph.add("m:::Shop##{m}",:return,stop: :receiver) }
      result = scan.apply([graph],tree,[[5,"/shop.rb",0]],core).first.close
      assert_nil result["m:::Shop#items"]
      result["m:::Shop#run"]&.type
    end
    assert_equal "::Integer",run.call("return {} if ok; [external]","a = items; a.size")
    assert_nil run.call("return nil if ok; [external]","items.size")
    assert_nil run.call("[external]","items.first")
    assert_nil run.call("[external]","items.size",Set[["Shop","items"]])
  end

  def test_shared_union_inputs
    graph = Chain::Graph.new
    graph.add("origin",:return,literal: "::String",requires: [:rbs])
    graph.add("origin",:return,literal: "nil")
    graph.add("copy",:pass,source: "origin")
    graph.add("wait",:pass,source: "origin")
    graph.add("wait",:gate,source: "review")
    graph.add("unknown",:pass,source: "origin")
    graph.add("unknown",:pass,stop: :outside)
    graph.add("receiver",:return,source: "origin",requires: [:free_result])
    scan = Chain::NominalClosure.new({"modules"=>{},"constants"=>[]},Set.new)
    scan.apply([graph],Prism.parse("").value,[],nil)
    assert_equal Set["::String","nil"],scan.facts["copy"]
    assert_equal %w[copy origin],scan.joined_inputs.keys.sort
    assert_empty scan.derived
  end

  def test_propagation
    assert_equal Set["::Integer","nil"],run_shop("if open; price; end")
    assert_nil run_shop("if open; price; else external; end")
    assert_nil run_shop("start")
  end

  def test_union_receiver
    assert_equal Set["::Integer"],run_shop("x = if open; self; else self; end; x.price")
    assert_nil run_shop("x = if open; self; end; x.price")
  end
end
