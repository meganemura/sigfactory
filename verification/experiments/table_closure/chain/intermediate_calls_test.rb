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
      SRC
      check = lambda do |line,expr = "shop.items(1)"|
        scan.gem_container([path,line,"items"],Prism.parse(expr).value.statements.body.first)
      end
      assert_equal Set["::Array"],check.call(1)
      assert_equal Set["::Hash"],check.call(4)
      assert_nil check.call(2)
      assert_nil check.call(3)
      assert_nil check.call(1,"shop.items")
      assert_nil check.call(5)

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
end
