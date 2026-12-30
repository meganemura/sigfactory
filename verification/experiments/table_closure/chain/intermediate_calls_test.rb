# frozen_string_literal: true

require "minitest/autorun"
require_relative "intermediate_calls"

class IntermediateCallsTest < Minitest::Test
  def test_local_container
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true},
      "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0,"first"=>0,"reverse"=>0}}}}
    run = lambda do |body,late = Set.new|
      tree = Prism.parse("class Shop; def run; #{body}; end; end").value
      scan = Chain::IntermediateCalls.new(table,late)
      g = Chain::Graph.new
      g.add("m:::Shop#run",:return,stop: :receiver)
      scan.apply([g],tree,[[2,"/shop.rb",0]],core).first.close["m:::Shop#run"]&.type
    end
    assert_equal "::Integer",run.call("a = [external]; a.reverse.size")
    assert_nil run.call("a = [external]; a.reverse.first")
    assert_nil run.call("a = [external]; a.reverse")
    assert_nil run.call("a = [external]; a.reverse.size",Set[["Array","reverse"]])
    assert_nil run.call("a = flag ? [external] : unknown; a.reverse.size")
  end

  def test_unsigned_gem_receiver
    require "tmpdir"
    Dir.mktmpdir do |dir|
      relative = "ruby/3.4.0/gems/shop-1.0/lib"
      FileUtils.mkdir_p("#{dir}/#{relative}")
      path = "/runbox/gems/#{relative}/shop.rb"
      core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT,gems: dir,pins: Set["shop-1.0"])
      scan = Chain::IntermediateCalls.new({"modules"=>{},"constants"=>[]},Set.new)
      scan.instance_variable_set(:@rbs,core)
      File.write("#{dir}/#{relative}/shop.rb",<<~SRC)
        def items(x); [x]; end
        def items(x); return nil if x; {}; end
        def items(x); eval(x); {}; end
        def items(x); {key: x}; end
        def items(x); return x if ok; flag ? self : :empty; end
        def items(x); return external if ok; x; end
        def items(x); x = external; x; end
        def items(x); case x; when 0 then "zero"; end; end
        define_method(:items) { |x| x }
        define_method("items") { |x| next external if flag; x }
        define_method(name) { |x| x }
        define_method(:other) { |x| x }
        define_method(:items) { |x| x }; define_method(:items) { |x| x }
        define_singleton_method("items") { |x| flag ? x : nil }
        def items(x); @a = nil; @a ||= 3; end
        def items(x); @a = false; @a ||= flag ? 3 : "ok"; end
        def items(x); @a ||= 3; end
        def items(x); @a = nil; change; @a ||= 3; end
        def items(x); @a = nil; @a ||= x; end
        def items(x); @b = nil; @a ||= 3; end
      SRC
      check = lambda do |line,expr = "shop.items(1)"|
        scan.gem_container([path,line,"items"],Prism.parse(expr).value.statements.body.first)
      end
      assert_equal Set["::Array"],check.call(1)
      assert_equal Set["::Hash"],check.call(4)
      assert_nil check.call(2)
      assert_nil check.call(3)
      assert_nil check.call(1,"shop.items")
      assert_nil check.call(21)
      exits = lambda do |line,arg = "1"|
        call = Prism.parse("shop.items(#{arg})").value.statements.body.first
        scan.gem_container([path,line,"items"],call,"::Shop")
      end
      assert_equal Set["nil","::Hash"],exits.call(2)
      assert_nil exits.call(3)
      assert_equal Set["::Integer","::Shop","::Symbol"],exits.call(5)
      assert_nil exits.call(5,"self")
      assert_nil exits.call(6)
      assert_nil exits.call(7)
      assert_equal Set["::String","nil"],exits.call(8)
      assert_equal Set["::Integer"],exits.call(9)
      assert_nil exits.call(9,"")
      (10..13).each { |line| assert_nil exits.call(line) }
      assert_equal Set["::Integer","nil"],exits.call(14)
      assert_equal Set["::Integer"],exits.call(15)
      assert_equal Set["::Integer","::String"],exits.call(16)
      (17..20).each { |line| assert_nil exits.call(line) }

      run = lambda do |body,late = Set.new|
        table = {"constants"=>["Shop"],"modules"=>{
          "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"items"=>[path,1,"items"]}},
          "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0}}}}
        tree = Prism.parse("class Shop; def run; #{body}; end; end").value
        graph = Chain::Graph.new
        graph.add("m:::Shop#run",:return,stop: :receiver)
        analyzer = Chain::IntermediateCalls.new(table,late)
        analyzer.apply([graph],tree,[[2,"/shop.rb",0]],core).first.close["m:::Shop#run"]&.type
      end
      assert_equal "::Integer",run.call("items(1).size")
      assert_nil run.call("items(1).size",Set[["Shop","items"]])
      assert_nil run.call("items.size")
      assert_nil run.call("items(1)")
    end
  end

  def test_container_parameter
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    table = {"constants"=>["Shop"],"modules"=>{
      "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"take"=>["/runbox/app/shop.rb",2,"take"]}},
      "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0,"first"=>0}},
      "Hash"=>{"objects"=>["Hash"],"methods"=>{"size"=>0}}}}
    run = lambda do |body,expr = "x.size"|
      tree = Prism.parse("class Shop\n def take(x); #{expr}; end\n def run; #{body}; end\nend").value
      graph = Chain::Graph.new
      graph.add("p:::Shop#take(x)",:pass,stop: :parameter_shape)
      graph.add("m:::Shop#take",:return,stop: :receiver)
      scan = Chain::IntermediateCalls.new(table,Set.new)
      result = scan.apply([graph],tree,[[5,"/shop.rb",0]],core).first.close
      assert_nil scan.facts["p:::Shop#take(x)"]
      result["m:::Shop#take"]&.type
    end
    assert_equal "::Integer",run.call("take([external]); take({})")
    assert_nil run.call("take([]); take(external)")
    assert_nil run.call("take([])","x.first")
    assert_nil run.call("take([])","x = external; x.size")
  end

  def test_dispatch_contract_union
    choose = lambda do |result,mode = :dispatch|
      type = RBS::Parser.parse_method_type("() -> (#{result})")
      Chain::FixedContracts.allocate.select([type],0,intermediate: mode)&.first
    end
    assert_equal Set["singleton(::Shop)","::Set","nil"],choose.call("singleton(::Shop) | ::Set[::String]?")
    assert_nil choose.call("singleton(::Shop) | ::Set[::String]?",false)
    assert_nil choose.call("singleton(::Shop) | ::Set[untyped]")
    assert_nil choose.call("singleton(::Shop) | ::Object")
    assert_nil choose.call("singleton(::Shop) | unknown")
  end

  def test_memo_initializer_and_later_writes
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"initialize"=>["/runbox/app/shop.rb",2,"initialize"]}}}}
    check = lambda do |init,extra = "",late = Set.new|
      scan = Chain::IntermediateCalls.new(table,late)
      tree = Prism.parse("class Shop\n def initialize; #{init}; end\n #{extra}\nend").value
      scan.apply([Chain::Graph.new],tree,[[5,"/shop.rb",0]],nil)
      d = Prism.parse("def items; @a ||= 3; end").value.statements.body.first
      scan.instance_variable_set(:@needs,Set.new)
      scan.instance_variable_set(:@signatures,[])
      catch(:unknown) { scan.memo_exits(d,d.body.body.last,"::Shop",[0,1]) }
    end
    assert_equal ["::Integer"],check.call("@a = nil")
    assert_equal Set["::String","::Integer"],check.call('@a = "s"').to_set
    assert_nil check.call("@a = nil","def replace; @a = external; end")
    assert_nil check.call("@a = nil","attr_writer :a")
    assert_nil check.call("@a = nil if flag")
    assert_nil check.call("@a = nil","",Set[["Shop","initialize"]])
  end

  def test_inherited_pinned_initializer
    require "tmpdir"
    Dir.mktmpdir do |dir|
      relative = "ruby/3.4.0/gems/shop-1.0/lib"
      FileUtils.mkdir_p("#{dir}/#{relative}")
      path = "/runbox/gems/#{relative}/shop.rb"
      check = lambda do |init,extra = "",late = Set.new|
        File.write("#{dir}/#{relative}/shop.rb","class Base\ndef initialize; #{init}; end\ndef items; @a ||= 1; end\n#{extra}\nend")
        table = {"constants"=>["Shop"],"modules"=>{
          "Shop"=>{"class"=>true,"objects"=>["Shop","Base"],"methods"=>{}},
          "Base"=>{"methods"=>{"initialize"=>[path,2,"initialize"]}}}}
        scan = Chain::IntermediateCalls.new(table,late)
        core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT,gems: dir,pins: Set["shop-1.0"])
        scan.apply([Chain::Graph.new],Prism.parse("class Shop; end").value,[[2,"/shop.rb",0]],core)
        scan.instance_variable_set(:@rbs,core)
        scan.instance_variable_set(:@needs,Set.new)
        scan.instance_variable_set(:@signatures,[])
        call = Prism.parse("shop.items").value.statements.body.first
        scan.gem_container([path,3,"items"],call,"::Shop")
      end
      assert_equal Set["::Integer"],check.call("@a = nil")
      assert_nil check.call("@a = nil","def change; @a = external; end")
      assert_nil check.call("@a = nil","attr_accessor :a")
      assert_nil check.call("@a = nil","",Set[["Base","initialize"]])
      assert_nil check.call("@a = external")
    end
  end

  def test_mixed_app_exits
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    check = lambda do |body,late = Set.new|
      table = {"constants"=>["Shop"],"modules"=>{
        "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{"wrap"=>["/runbox/app/shop.rb",2,"wrap"]}},
        "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0}},
        "String"=>{"objects"=>["String"],"methods"=>{"size"=>0}}}}
      tree = Prism.parse("class Shop\n def wrap(x); #{body}; end\n def run; wrap([]).size; end\nend")
      assert tree.success?
      graph = Chain::Graph.new
      graph.add("m:::Shop#run",:return,stop: :receiver)
      scan = Chain::IntermediateCalls.new(table,late)
      scan.apply([graph],tree.value,[[5,"/shop.rb",0]],core).first.close["m:::Shop#run"]&.type
    end
    assert_equal "::Integer",check.call('return x if flag; "ok"')
    assert_nil check.call('return x if flag; external')
    assert_nil check.call('x = external; return x if flag; "ok"')
    assert_nil check.call('return x if flag; "ok"',Set[["Shop","wrap"]])
  end
end
