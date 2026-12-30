# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_arguments"

class NominalArgumentsTest < Minitest::Test
  def test_parent_argument
    id = "p:::Shop#take(x)"
    table = {"constants"=>%w[Shop Branch],"modules"=>{}}
    %w[Shop Branch].each_with_index do |name,i|
      table["modules"][name] = {"class"=>true,"objects"=>[name,"Shop"].uniq,
        "methods"=>{"take"=>["/runbox/app/shop.rb",i+1,"take"]}}
    end
    run = lambda do |body,late = Set.new|
      tree = Prism.parse("class Shop; def take(x); x; end; end\nclass Branch < Shop; def take(x); #{body}; end; end")
      assert tree.success?
      graph = Chain::Graph.new
      graph.add(id,:pass,stop: :parameter_shape)
      scan = Chain::NominalArguments.new(table,late)
      scan.apply([graph],tree.value,[[3,"/shop.rb",0]],nil)
      scan.facts[id]
    end
    assert_equal Set["::Integer"],run.call("super(1)")
    assert_nil run.call("super(1)",Set[["Shop","take"]])
    assert_nil run.call("super(1) if ok; super")
    assert_nil run.call("super(external)")
  end

  def test_literal_message

    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("send(:take, value)").facts[id]
    assert_equal Set["::Integer"],infer('public_send("take", x: value)',formal: "x:").facts[id]
    assert_nil infer("send(name, value)").facts[id]
    assert_nil infer("send(:take, value)",Set[["Kernel","send"]]).facts[id]
    assert_nil infer("send(:take, external); take(value)").facts[id]
  end

  def test_static_splats

    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("take(*[value])").facts[id]
    assert_equal Set["::Integer"],infer("take(*[], **{x: value})",formal: "x:").facts[id]
    assert_equal Set["::Integer"],infer("take(*[false, value], **{})",formal: "a, x").facts[id]
    assert_nil infer("take(*[value, *more])").facts[id]
    assert_nil infer("take(**{x: value, **more})",formal: "x:").facts[id]
    assert_nil infer("take(**{x: value}, x: false)",formal: "x:").facts[id]
    assert_nil infer("take(*[value, false])").facts[id]
  end

  def test_dynamic_rest_boundaries
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("take(value, *more)",formal: "x, *r").facts[id]
    assert_equal Set["::Integer"],infer("take(*more, *other, value)",formal: "*r, x").facts[id]
    assert_equal Set["::Integer"],infer("take(*more, x: value)",formal: "*r, x:").facts[id]
    assert_nil infer("take(*more, value)",formal: "x, *r").facts[id]
    assert_nil infer("take(value, *more)",formal: "*r, x").facts[id]
    assert_nil infer("take(*more, x: value)",formal: "*r, x").facts[id]
  end

  def test_rest_boundaries

    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("take(value, false)",formal: "x, *r").facts[id]
    assert_equal Set["::Integer"],infer("take(false, nil, value)",formal: "a, *r, x").facts[id]
    assert_equal Set["nil"],infer("take(value)",formal: "x = nil, *r, z").facts[id]
    assert_equal Set["::Integer"],infer("take(1, x: value, y: false)",formal: "*r, x:, **kw").facts[id]
    assert_nil infer("take(value)",formal: "a, *r, x").facts[id]
    assert_nil infer("take(*args)",formal: "*r, x").facts[id]
    assert_nil infer("take(y: false)",formal: "x:, **kw").facts[id]
    assert_nil infer("take(value)",formal: "*x").facts[id]
    assert_nil infer("take(x: value)",formal: "**x").facts[id]
  end

  def test_constructor
    id = "p:::Shop#initialize(x)"
    assert_equal Set["::Integer"],infer("Shop.new(value)",ctor: true).facts[id]
    assert_nil infer("Shop.new(value)",ctor: true,override: true).facts[id]
    assert_nil infer("Shop.new(value)",Set[["Shop","initialize"]],ctor: true).facts[id]
    assert_nil infer("Shop.new(value); klass.new(false)",ctor: true).facts[id]
    assert_nil infer("Shop.new(value); initialize(false)",ctor: true).facts[id]
  end

  def test_review_replacement_requires_callee_result
    id = "m:::Shop#run"
    target = "m:::Shop#price"
    fee = "review:" + JSON.generate([id,0,0])
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}}}
    tree = Prism.parse("class Shop\n def price; external; end\n def run; self.price; end\nend").value
    [Set.new,Set[["Shop","price"]]].each do |late|
      graph = Chain::Graph.new
      graph.add(id,:return,source: "root",requires: [:free_result])
      graph.add(id,:gate,source: fee)
      graph.add(target,:return,stop: :outside)
      scan = Chain::NominalArguments.new(table,late)
      result = scan.apply([graph],tree,[[5,"/shop.rb",0]],nil).first
      assert_nil result.close[id]
      assert_equal(late.empty? ? [target] : ["root",fee],result.rows[id].map(&:source))
    end
  end

  def test_review_from_local_context
    id = "m:::Shop#run"
    target = "m:::Shop#price"
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"],"item"=>["/runbox/app/shop.rb",3,"item"]}}}}
    check = lambda do |body,late = Set.new,rootless: false|
      tree = Prism.parse("class Shop\n def price; external; end\n def item; self; end\n def run; #{body}; end\nend").value
      graph = Chain::Graph.new
      if rootless
        graph.add(id,:return,stop: :receiver)
      else
        graph.add(id,:return,source: "root",requires: [:free_result])
      end
      2.times { |i| graph.add(id,:gate,source: "review:" + JSON.generate([id,0,i])) }
      graph.add(target,:return,stop: :outside)
      graph.add("m:::Shop#item",:return,literal: "::Shop")
      scan = Chain::NominalArguments.new(table,late)
      result = scan.apply([graph],tree,[[6,"/shop.rb",0]],nil).first
      assert_nil result.close[id]
      scan.review_routes.values
    end
    assert_equal [target,target],check.call("x = item; x.price")
    assert_equal [target,target],check.call("x = item; x.price",rootless: true)
    assert_empty check.call("x = external; x.price",rootless: true)
    assert_empty check.call("x = item; x.price",Set[["Shop","price"]],rootless: true)
    assert_equal [target,target],check.call("x = item; y = x.price; audit(y); z = y; z")
    assert_empty check.call("x = item; y = x.price; y = external; y")
    assert_empty check.call("x = item; y = x.price if ok; y")
    assert_empty check.call("x = item; y = x.price; binding; y")
    assert_empty check.call("x = item; x.price",Set[["Shop","price"]])
    assert_empty check.call("x = item; x = external; x.price")
    assert_empty check.call("return 1 if ok; x = item; x.price")
  end

  def test_application_options
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("take(value, tax: true)",formal: "x, options").facts[id]
    assert_equal Set["::Integer"],infer("take(1, **{tax: false})",formal: "x, options = {}").facts["m:::Shop#run"]
    assert_nil infer("take(tax: 1)",formal: "x").facts[id]
    assert_nil infer("take(1, **opts)",formal: "x, options").facts[id]
    assert_nil infer("take(1, tax: true)",formal: "x, **nil").facts[id]
    assert_nil infer("take(tax: 1)",formal: "x, options").facts[id]
  end

  def test_review_with_trailing_options

    id = "m:::Shop#run"
    root = "m:::Shop#item"
    fee = "review:" + JSON.generate([id,0,0])
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"],"item"=>["/runbox/app/shop.rb",3,"item"]}}}}
    run = lambda do |args,late = Set.new|
      tree = Prism.parse("class Shop\n def price; external; end\n def item(key,options); external; end\n def run; item(#{args}).price; end\nend").value
      graph = Chain::Graph.new
      graph.add(root,:return,literal: "::Shop")
      graph.add(id,:return,source: root,requires: [:free_result])
      graph.add(id,:gate,source: fee)
      graph.add("m:::Shop#price",:return,stop: :outside)
      scan = Chain::NominalArguments.new(table,late)
      result = scan.apply([graph],tree,[[6,"/shop.rb",0]],nil).first
      assert_nil result.close[id]
      scan.review_routes[fee]
    end
    assert_equal "m:::Shop#price",run.call("1, tax: true")
    assert_nil run.call("tax: true")
    assert_nil run.call("1, **opts")
    assert_nil run.call("1, tax: true",Set[["Shop","item"]])
  end

  def test_review_through_typed_field


    id = "m:::Shop#run"
    root = "v:::Shop@item"
    fee = "review:" + JSON.generate([id,0,0])
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/app/shop.rb",2,"price"]}}}}
    tree = Prism.parse("class Shop\n def price; external; end\n def run; @item.price; end\nend").value
    [Set.new,Set[["Shop","price"]]].each do |late|
      graph = Chain::Graph.new
      graph.add(root,:write,literal: "::Shop")
      graph.add(id,:return,source: root,requires: [:free_result])
      graph.add(id,:gate,source: fee)
      graph.add("m:::Shop#price",:return,stop: :outside)
      scan = Chain::NominalArguments.new(table,late)
      result = scan.apply([graph],tree,[[5,"/shop.rb",0]],nil).first
      assert_nil result.close[id]
      assert_equal(late.empty? ? ["m:::Shop#price"] : [root,fee],result.rows[id].map(&:source))
    end
  end

  def test_defaults
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer","nil"],infer("s = self; s.take; s.take(value)",formal: "x = nil").facts[id]
    assert_equal Set["::Integer","::String"],infer('s = self; s.take; s.take(x: "hat")',formal: "x: value").facts[id]
    assert_equal Set["::Integer"],infer("s = self; s.take(value)",formal: "x = external").facts[id]
    assert_nil infer("s = self; s.take; s.take(value)",formal: "x = external").facts[id]
    assert_nil infer("unknown = 3; s = self; s.take",formal: "x = unknown").facts[id]
    assert_nil infer("1",formal: "x: 3").facts[id]
  end

  def test_block_and_short_circuit
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("s = self; s.take(value) { false }").facts[id]
    assert_equal Set["::Integer"],infer("s = self; s.take(value, &callback)").facts[id]
    assert_equal Set["::Integer"],infer("s = ok ? self : nil; s&.take(value)").facts[id]
    assert_equal Set["::Integer"],infer("s = self; nil&.take(external); s.take(1)").facts[id]
    assert_nil infer("nil&.take(1)").facts[id]
    assert_nil infer("s = ok ? self : false; s&.take(1)").facts[id]
    assert_nil infer("s = self; s.take(*values) { 1 }").facts[id]
  end

  def test_sibling_scope
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("s = self; items.each { |x| log(x) }; s.take(value)").facts[id]
    assert_nil infer("s = self; items.each { s = other }; s.take(value)").facts[id]
    assert_nil infer("s = self; items.each { binding }; s.take(value)").facts[id]
    assert_nil infer("s = self; items.each { s.take(1) }; s.take(value)").facts[id]
    assert_nil infer("s = self; later = -> { s = other }; s.take(value)").facts[id]
  end
  def infer(body,late = Set.new,formal: "x",ctor: false,override: false,factory: false,callee: "x",stop: nil)
    method = ctor ? :initialize : :take
    source = "class Shop\n def #{method}(#{formal}); #{callee}; end\n def #{"self." if factory}run; #{body}; end\n def value; return 1; end\nend"
    tree = Prism.parse(source)
    assert tree.success?
    methods = %W[#{method} run value].each_with_index.to_h { |m,i| [m,["/runbox/app/shop.rb",i+2,m]] }
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}}
    table["modules"]["Shop"]["objects"] << "Kernel"
    table["modules"]["Kernel"] = {"methods"=>{"send"=>0,"public_send"=>0}}
    if ctor
      table["modules"]["Shop"].merge!("itself"=>["<Shop>","Class"],"own"=>override ? {"new"=>["custom",1,"new"]} : {})
      table["modules"]["Shop"]["own"]["run"] = methods.delete("run") if factory
      table["modules"]["Class"] = {"methods"=>{"new"=>0}}
    end
    table["constants"] << "Market"
    table["modules"]["Integer"] = {"objects"=>["Integer"],"methods"=>{"take"=>["integer",1,"take"]}}
    table["modules"]["Market"] = {"class"=>true,"itself"=>["<Market>"],"own"=>{"take"=>["market",1,"take"]}}
    scan = Chain::NominalArguments.new(table,late)
    graph = Chain::Graph.new
    graph.add("p:::Shop##{method}(x)",:pass,stop: stop || (formal == "x" ? :no_visible_call : :parameter_shape))
    %W[#{method} run value].each { |name| graph.add("m:::Shop#{factory && name == "run" ? "." : "#"}#{name}",:return,stop: :control_flow) }
    contracts = Object.new
    def contracts.resolve(*) = nil
    scan.apply([graph],tree.value,[[6,"/shop.rb",0]],contracts)
    scan
  end

  def test_joined_receiver
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("if ok; s = self; else; s = 1; end; s.take(value)").facts[id]
    assert_equal Set["::Integer"],infer("case n; when 1; s = self; else; s = self; end; s.take(value)").facts[id]
    assert_nil infer("if ok; s = self; end; s.take(value)").facts[id]
    assert_nil infer("unless ok; s = self; else; s = external; end; s.take(value)").facts[id]
    assert_nil infer("if ok; s = self; else; s = self; end; s = external; s.take(value)").facts[id]
    assert_nil infer("if ok; s = self; else; t = self; end; s.take(value)").facts[id]
  end

  def test_shared_early_exits
    id = "m:::Shop#run"
    calls = "take(external); take(1)"
    assert_equal Set["::Integer","nil"],infer(calls,callee: "return if ok; x").facts[id]
    assert_equal Set["::Integer","::String"],infer(calls,callee: 'return x if ok; "s"').facts[id]
    assert_equal Set["::Integer","nil"],infer(calls,callee: "if ok; return x if done; nil; else; x; end").facts[id]
    assert_nil infer(calls,callee: "return external if ok; x").facts[id]
    assert_nil infer(calls,callee: "x = external; return 1 if ok; x").facts[id]
    assert_nil infer(calls,callee: "return x, 1 if ok; x").facts[id]
  end

  def test_branch_projection

    id = "m:::Shop#run"
    calls = "take(external); take(1)"
    assert_equal Set["::Integer","nil"],infer(calls,callee: "x if ok").facts[id]
    assert_equal Set["::Integer","::String"],infer(calls,callee: 'case ok; when true; x; else; "s"; end').facts[id]
    assert_nil infer(calls,callee: "ok ? x : external").facts[id]
    assert_nil infer(calls,callee: "if (x = external); x; else; 1; end").facts[id]
    assert_nil infer(calls,callee: "if binding; x; else; 1; end").facts[id]
  end

  def test_call_specific_projection


    id = "m:::Shop#run"
    assert_equal Set["::Integer"],infer("take(false); take(1)").facts[id]
    assert_equal Set["::Integer"],infer("take(x: false); take(x: 1)",formal: "x:").facts[id]
    assert_nil infer("take(external)").facts[id]
    assert_nil infer("take(1)",Set[["Shop","take"]]).facts[id]
  end

  def test_argument_after_result
    scan = infer("s = self; s.take(value)",callee: "y = x; y")
    assert_equal Set["::Integer"],scan.facts["p:::Shop#take(x)"]
    assert_equal Set["::Integer"],scan.facts["m:::Shop#take"]
    assert_operator scan.rounds.size,:>=,3
  end

  def test_factory_arguments
    id = "p:::Shop#initialize(x)"
    assert_equal Set["::Integer","nil"],infer("new(1); self.new(nil)",ctor: true,factory: true).facts[id]
    assert_nil infer("new(1)",ctor: true).facts[id]
    assert_nil infer("new(1); items.each { new(false) }",ctor: true,factory: true).facts[id]
    assert_nil infer("new(1)",ctor: true,factory: true,override: true).facts[id]
    assert_nil infer("new(1)",Set[["Shop","new"]],ctor: true,factory: true).facts[id]
  end

  def test_class_aliases
    id = "p:::Shop#initialize(x)"
    assert_equal Set["::Integer"],infer("k = Shop; c = k; c.new(value)",ctor: true).facts[id]
    assert_equal Set["::Shop"],infer("k = Shop; k.new(value)",ctor: true).facts["m:::Shop#run"]
    assert_nil infer("k = Shop; k = external; k.new(value)",ctor: true).facts[id]
    assert_nil infer("k = ok ? Shop : external; k.new(value)",ctor: true).facts[id]
    assert_nil infer("k = Shop; binding; k.new(value)",ctor: true).facts[id]
    body = "take(value); k = ok ? Market : ::Market; k.take(false)"
    assert_equal Set["::Integer"],infer(body).facts["p:::Shop#take(x)"]
  end

  def test_distinct_dispatch
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("take(value); Market.take(*args)").facts[id]
    assert_equal Set["::Integer"],infer("s = ok ? self : 1; s.take(value)").facts[id]
    assert_nil infer("Market.take(value)").facts[id]
    assert_nil infer("take(value); Market.take(false)",Set[["Market","take"]]).facts[id]
  end

  def test_unknown_or_conflicting_calls
    id = "p:::Shop#take(x)"
    assert_nil infer("s = self; s.take(value); unknown.take(1)").facts[id]
    assert_nil infer("s = self; s.take(value)",Set[["Shop","take"]]).facts[id]
    assert_nil infer("s = self; s.take(external)").facts[id]
    assert_equal Set["::Integer","nil"],infer("s = self; s.take(value); s.take(nil)").facts[id]
  end

  def test_revisit_all_actuals
    id = "p:::Shop#take(x)"
    assert_equal Set["::Integer"],infer("a = 1; take(a)",stop: :local_binding).facts[id]
    assert_nil infer("a = 1; take(a); take(external)",stop: :local_binding).facts[id]
    assert_nil infer("a = 1; take(a)",stop: :unavailable).facts[id]
    scan = infer("take(1)")
    graph = Chain::Graph.new
    graph.add(id,:pass,stop: :local_binding)
    graph.add(id,:gate,source: "review:shop")
    refute scan.revisit_parameter?(graph.rows[id])
  end

  def test_block_context
    id = "p:::Shop#take(x)"
    # An explicit class receiver and literal actual survive
    # rebinding self. A block parameter, implicit call or self does not.
    run = lambda do |expr|
      code = "class Shop\n def self.take(x); x; end\n def run; other.instance_exec { |v| #{expr} }; end\nend"
      methods = {"take"=>["/runbox/app/shop.rb",2,"take"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>"],"own"=>methods,"methods"=>{}}}
      scan = Chain::NominalArguments.new({"constants"=>["Shop"],"modules"=>mods},Set.new)
      graph = Chain::Graph.new
      key = scan.parameter_id(["::Shop",true,"take"],:x)
      graph.add(key,:pass,stop: :no_visible_call)
      scan.apply([graph],Prism.parse(code).value,[[5,"/shop.rb",0]],nil)
      scan.facts[key]
    end
    assert_equal Set["::Symbol"],run.call("::Shop.take(:price)")
    assert_nil run.call("::Shop.take(v)")
    assert_nil run.call("::Shop.take(self)")
    assert_nil run.call("::Shop.take(value)")
    assert_nil run.call("::Shop.take(:price); take(1)")
    assert_nil infer("run { self.take(1) }").facts[id]
  end
end
