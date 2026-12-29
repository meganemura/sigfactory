# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "nominal_contracts"
require_relative "nominal_closure"

class NominalContractsTest < Minitest::Test
  def choose(*types)
    Chain::FixedContracts.allocate.select(types.map { |t| RBS::Parser.parse_method_type(t) },1)
  end

  def test_shop_keywords
    shop = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
    parse = ->(args) { shop.contract_arguments(Prism.parse("shop.price(#{args})").value.statements.body.first) }
    types = ["(id: ::Integer, ?tax: bool) -> ::Integer","(code: ::String) -> ::String"].map { |t| RBS::Parser.parse_method_type(t) }
    select = ->(kw) { Chain::FixedContracts.allocate.select(types,0,keywords: kw) }
    assert_equal Set["::Integer"],select.call(parse.call("id: 1, tax: true").last).first
    assert_equal Set["::String"],select.call(parse.call('**{code: "a"}').last).first
    assert_nil select.call([:tax])
    assert_nil select.call([:id,:extra])
    assert_nil parse.call("**options")
    assert_nil parse.call("id: 1, id: 2")
    types << RBS::Parser.parse_method_type("(::Hash[::Symbol, ::Integer]) -> ::Symbol")
    assert_nil select.call([:id])
  end

  def test_union_and_unknown

    overloads = ["(::String) -> ::Integer","(::Integer) -> ::String"].map { |t| RBS::Parser.parse_method_type(t) }
    assert_equal Set["::String"],Chain::FixedContracts.allocate.select(overloads,1,["::Integer"]).first
    assert_equal Set["::Integer"],choose("() -> ::String","(::String) -> ::Integer").first
    assert_equal Set["::String","::Integer"],choose("(::Integer) -> ::String","(::String) -> ::Integer").first
    assert_nil choose("(untyped) -> ::Integer")
    assert_nil choose("(::Integer) -> untyped","(::String) -> ::Integer")
    assert_nil choose("() -> ::String")
  end

  def test_constructor_initializer_stays_pending
    tree = Prism.parse("class Shop; ITEM = Shop.new; def item; ITEM; end; end").value
    shop = {"class"=>true,"itself"=>["<Shop>","Class"],"own"=>{}}
    table = {"modules"=>{"Shop"=>shop,"Class"=>{"methods"=>{"new"=>0}}},
      "constants"=>["Shop"],"others"=>["Shop::ITEM"]}
    [Set.new,Set[["Shop","new"]]].each do |late|
      scan = Chain::NominalContracts.new(table,late)
      graph = Chain::Graph.new
      graph.add("m:::Shop#item",:return,stop: :receiver)
      result = scan.apply([graph],tree,[[2,"/shop.rb",0]],nil).first
      assert_nil result.close["m:::Shop#item"]
      assert_equal late.empty? ? [Set["::Shop"]] : [],scan.initializer_candidates.values.map(&:first)
    end
  end

  def test_initializer_contract_stays_pending

    tree = Prism.parse('class Shop; SIZE = "hat".size; def cost; SIZE; end; end').value
    table = {"modules"=>{"Shop"=>{"class"=>true},"String"=>{"objects"=>["String"],"methods"=>{"size"=>0}}},
      "constants"=>["Shop"],"others"=>["Shop::SIZE"]}
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    [Set.new,Set[["String","size"]]].each do |late|
      scan = Chain::NominalContracts.new(table,late)
      graph = Chain::Graph.new
      graph.add("m:::Shop#cost",:return,stop: :receiver)
      result = scan.apply([graph],tree,[[2,"/shop.rb",0]],core).first
      assert_nil result.close["m:::Shop#cost"]
      assert_empty scan.contracts
      expected = late.empty? ? [Set["::Integer"]] : []
      assert_equal expected,scan.initializer_candidates.values.map(&:first)
    end
  end

  def test_inherited_self_result
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    table = {"constants"=>["Shop"],"modules"=>{
      "Shop"=>{"class"=>true,"objects"=>["Shop","Kernel"],"methods"=>{}},
      "Kernel"=>{"methods"=>{"itself"=>0}}}}
    call = Prism.parse("self.itself").value.statements.body.first
    key = ["::Shop",false,"run"]
    scan = Chain::NominalContracts.new(table,Set.new)
    values,used = scan.contract(call,key,core)
    assert_equal Set["::Shop"],values
    assert_equal [["Kernel",false,"itself","() -> self"]],used
    assert_nil core.resolve("Kernel",false,"itself",0)
    assert_nil core.resolve("Kernel",false,"itself",0,receiver: "::Array")
    assert_nil Chain::NominalContracts.new(table,Set[["Shop","itself"]]).contract(call,key,core)
    optional = RBS::Parser.parse_method_type("() -> self?")
    assert_equal Set["::Shop","nil"],core.select([optional],0,receiver: "::Shop").first
    assert_nil core.select([optional],0,receiver: "untyped")
  end

  def test_erased_receiver_only
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    generic = RBS::Parser.parse_method_type("[A] () -> ::Hash[::String, A]")
    assert_nil core.select([generic],0)
    assert_equal Set["::Hash"],core.select([generic],0,intermediate: true).first
    opaque = RBS::Parser.parse_method_type("() -> ::Array[untyped]")
    assert_nil core.select([opaque],0,intermediate: true)
    table = {"constants"=>["Shop"],"modules"=>{"Shop"=>{"class"=>true},
      "Hash"=>{"objects"=>["Hash"],"methods"=>{"size"=>0,"[]"=>0}},
      "Array"=>{"objects"=>["Array"],"methods"=>{"size"=>0,"first"=>0,"reverse"=>0}}}}
    run = lambda do |body|
      tree = Prism.parse("class Shop; def run; #{body}; end; end").value
      scan = Chain::NominalClosure.new(table,Set.new)
      g = Chain::Graph.new
      g.add("m:::Shop#run",:return,stop: :receiver)
      scan.apply([g],tree,[[2,"/shop.rb",0]],core).first.close["m:::Shop#run"]&.type
    end
    assert_equal "::Integer",run.call("a = [external]; a.size")
    assert_equal "::Integer",run.call("h = {x: external}; h.size")
    assert_nil run.call("h = {x: external}; h[:x]")
    assert_equal "::Integer",run.call("a = [external].reverse; a.size")
    assert_nil run.call("a = [external]; a.first")
    assert_nil run.call("a = [external]; a = external; a.size")
    assert_nil run.call("[external].reverse")
  end

  def test_forwarded_gem_block
    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      File.write(source,<<~RUBY)
        class Shop
          price = proc { 1 }
          define_method(:price, &price)
          define_method(:label, -> { :hat })
          changed = proc { 2 }
          changed = other
          define_method(:stock, changed)
          unknown = proc { 3 }
          define_method(name, unknown)
        end
      RUBY
      scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
      assert_equal "::Integer",scan.gem_literal(source,2,"price")
      assert_equal "::Symbol",scan.gem_literal(source,4,"label")
      assert_equal :other_block,scan.gem_literal(source,5,"stock")
      assert_equal :other_block,scan.gem_literal(source,8,"unknown")
      assert_equal :other_block,scan.gem_literal(source,2,"other")
    end
  end

  def test_generated_gem_exits
    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      File.write(source,<<~RUBY)
        class Shop
          define_method(:price) { 1 }
          define_singleton_method("open") { ok ? true : false }
          define_method(name) { 1 }
          define_method(:price) { external }
          define_method(:price) { 1 }; define_method(:price) { 2 }
        end
      RUBY
      scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
      assert_equal "::Integer",scan.gem_literal(source,2,"price")
      assert_equal "bool",scan.gem_literal(source,3,"open")
      assert_equal :name_mismatch,scan.gem_literal(source,2,"open")
      assert_equal :computed_name,scan.gem_literal(source,4,"price")
      assert_equal :other_exit,scan.gem_literal(source,5,"price")
      assert_equal :ambiguous_generator,scan.gem_literal(source,6,"price")
    end
  end

  def test_gem_exits
    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      File.write(source,<<~RUBY)
        class Shop
          def open; return false if closed; true; end
          def price; return external if sale; 1; end
          def code; if ok; "ok"; end; end
          def label; case key; when 1; :a; else :b; end; end
          def unsafe; yield; 1; end
        end
      RUBY
      scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
      assert_equal "bool",scan.gem_literal(source,2,"open")
      assert_equal :no_body,scan.gem_literal(source,3,"open")
      assert_equal :other_exit,scan.gem_literal(source,3,"price")
      assert_equal :union,scan.gem_literal(source,4,"code")
      assert_equal "::Symbol",scan.gem_literal(source,5,"label")
      assert_equal :control,scan.gem_literal(source,6,"unsafe")
    end
  end

  def test_shop_options_hash
    scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
    check = lambda do |params,args|
      tree = Prism.parse("def price(#{params}); true; end; price(#{args})")
      assert tree.success?
      d,call = tree.value.statements.body
      scan.positional_shape?(d.parameters,call)
    end
    assert check.call("options","id: 1, tax: true")
    assert check.call("id, options = {}","1, **{tax: true}")
    assert check.call("*args","id: 1")
    refute check.call("id, options","id: 1")
    refute check.call("options","1, tax: true")
    refute check.call("options","**options")
    refute check.call("options","**{}")
    refute check.call("options, **nil","id: 1")
    refute check.call("options, tax:","id: 1")
  end

  def test_gem_local_exits
    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      call = Prism.parse("price").value.statements.body.first
      run = lambda do |body|
        File.write(source,"class Shop; def price; #{body}; end; end")
        scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
        scan.gem_literal(source,1,"price",call: call,receiver: "::Shop")
      end
      assert_equal Set["::Shop","nil"],run.call("x = self; y = x; return y if ok; nil")
      assert_equal Set["::Integer"],run.call("x = 1")
      assert_equal :other_exit,run.call("x = 1 if ok; x")
      assert_equal :other_exit,run.call("x = 1; items.each { x = false }; x")
      assert_equal :other_exit,run.call("x = 1; x ||= 2; x")
      assert_equal :other_exit,run.call("x = external; x")
      assert_equal :control,run.call("x = 1; binding; x")
    end
  end

  def test_independent_gem_block


    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      File.write(source,<<~SRC)
        class Shop
          def price; list.each { |v| audit(v) }; 2; end
          def early; list.each { return false }; 2; end
          def dependent; list.map { 1 }; end
          def escape; list.each { break 1 }; 2; end
          def guard; return self if list.any? { |v| v }; nil; end
        end
      SRC
      scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
      run = lambda do |line,name|
        call = Prism.parse(name).value.statements.body.first
        scan.gem_literal(source,line,name,call: call,receiver: "::Shop")
      end
      assert_equal Set["::Integer"],run.call(2,"price")
      assert_equal :control,run.call(3,"early")
      assert_equal :other_exit,run.call(4,"dependent")
      assert_equal :control,run.call(5,"escape")
      assert_equal Set["::Shop","nil"],run.call(6,"guard")
      assert_equal :control,scan.gem_literal(source,2,"price")
    end
  end

  def test_gem_call_exits

    Dir.mktmpdir do |dir|
      source = File.join(dir,"shop.rb")
      File.write(source,"class Shop\n def price(x); return nil if x; self; end\n def other; ok ? 1 : external; end\nend")
      scan = Chain::NominalContracts.new({"modules"=>{},"constants"=>[]},Set.new)
      call = ->(text) { Prism.parse(text).value.statements.body.first }
      assert_equal Set["nil","::Shop"],scan.gem_literal(source,2,"price",call: call.call("price(1)"),receiver: "::Shop")
      assert_equal :shape,scan.gem_literal(source,2,"price",call: call.call("price"),receiver: "::Shop")
      assert_equal :other_exit,scan.gem_literal(source,3,"other",call: call.call("other"),receiver: "::Shop")
      assert_equal :no_body,scan.gem_literal(source,3,"price",call: call.call("price(1)"),receiver: "::Shop")
    end
  end

  def test_locked_git_source

    Dir.mktmpdir do |dir|
      repo = File.join(dir,"original")
      lib = File.join(repo,"shop/lib")
      FileUtils.mkdir_p(lib)
      File.write("#{lib}/shop.rb","class Shop; end")
      assert system("git","init","-q",repo)
      assert system("git","-C",repo,"add","shop/lib/shop.rb")
      assert system("git","-C",repo,"-c","user.name=Shop","-c","user.email=shop@example.invalid","commit","-qm","fixture")
      rev = IO.popen(["git","-C",repo,"rev-parse","HEAD"], &:read).strip
      prefix = rev[0,12]
      File.rename(repo,"#{dir}/fetch-store-#{prefix}")
      path = "ruby/3.4.0/bundler/gems/store-#{prefix}/shop/lib/shop.rb"
      source = File.join(dir,path)
      FileUtils.mkdir_p(File.dirname(source))
      core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT,
        gems: dir,git_pins: {["shop",prefix]=>rev},cache: dir)
      assert_equal :source_missing,core.git_source("/runbox/gems/#{path}")
      File.write(source,"class Shop; end")
      assert_equal source,core.git_source("/runbox/gems/#{path}").last
      File.write(source,"class Shop; def changed; end; end")
      assert_equal :source_mismatch,core.git_source("/runbox/gems/#{path}")
    end
  end

  def test_bundled_contract

    Dir.mktmpdir do |dir|
      relative = "ruby/3.4.0/gems/shop-1.0"
      root = File.join(dir,relative)
      FileUtils.mkdir_p("#{root}/lib")
      File.write("#{root}/lib/shop.rb","class Shop; def price; 1; end; end")
      core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT,gems: dir,pins: Set["shop-1.0"])
      path = "/runbox/gems/#{relative}/lib/shop.rb"
      assert_equal :no_signature_files,core.gem_contract(path,"Shop",false,"price")
      Dir.mkdir("#{root}/sig")
      File.write("#{root}/sig/shop.rbs","class Shop\n  def price: () -> Integer\n  def item: (Integer) -> String\n          | (String) -> Symbol\nend\n")
      assert_equal "::Integer",core.gem_contract(path,"Shop",false,"price").first
      assert_equal :no_invariant,core.gem_contract(path,"String",false,"size")
      assert_equal :no_match,core.gem_contract(path,"String",false,"size",actual: [])
      assert_equal Set["::String"],core.gem_contract(path,"Shop",false,"item",actual: ["::Integer"]).first
      assert_equal Set["::String","::Symbol"],core.gem_contract(path,"Shop",false,"item",actual: [nil]).first
      assert_equal :no_match,core.gem_contract(path,"Shop",false,"item",actual: [])
      assert_equal :unverified_path,core.gem_contract(path.sub("shop-1.0","shop-2.0"),"Shop",false,"price")
    end
  end

  def test_shared_external_token
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    token = "external:" + JSON.generate([["::String",false,"size"],nil])
    run = lambda do |info,late|
      table = {"modules"=>{"String"=>{"objects"=>["String"],"methods"=>{"size"=>info}}},"constants"=>[]}
      scan = Chain::NominalContracts.new(table,late)
      graph = Chain::Graph.new
      graph.add(token,:contract,stop: :outside)
      scan.apply([graph,[],Set[token]],Prism.parse("").value,[],core).first.close[token]
    end
    assert_equal "::Integer",run.call(0,Set.new).type
    assert_nil run.call(["/gems/shop.rb",2,"size"],Set.new)
    assert_nil run.call(0,Set[["String","size"]])
    assert_nil core.invariant("String",false,"[]")
    assert_nil core.invariant("Kernel",false,"itself")
  end

  def test_native_only
    methods = {"size"=>0}
    table = {"modules"=>{"String"=>{"objects"=>["String"],"methods"=>methods}},"constants"=>[]}
    scan = Chain::NominalContracts.new(table,Set.new)
    core = Chain::FixedContracts.new(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT)
    call = Prism.parse('"item".size').value.statements.body.first
    key = ["::Shop",false,"run"]
    assert_equal Set["::Integer"],scan.contract(call,key,core).first
    methods["size"] = ["shop.rb",1,"size"]
    assert_nil scan.contract(call,key,core)
  end
end
