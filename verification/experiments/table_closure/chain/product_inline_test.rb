# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_inline"

class ProductInlineTest < Minitest::Test
  OUT = "m:::Shop#package"
  INPUT = "p:::Shop#package(x)"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def trial(expr,params: "x",body: "x",late: Set.new,line: 3,input: "::String")
    tree = Prism.parse(<<~SRC)
      class Shop
        def package(x); #{expr}; end
        def choose(#{params}); #{body}; end
        def relay(x); choose(x); end
      end
    SRC
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "choose"=>["/runbox/app/shop.rb",line,"choose"],"relay"=>["/runbox/app/shop.rb",4,"relay"]}},
      "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}}}
    scan = Chain::ProductInline.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[6,"/shop.rb",0]],PINS)
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).find { |n| n.location.start_line == 2 }
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(INPUT,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],INPUT=>input ? [:typed,input] : [:untyped,nil]}
    m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",false,"package"],call.type,call.location.start_offset,call.location.end_offset]
    app = scan.apply_inline(m,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]},Set[OUT])
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    [app,fees]
  end

  def proof(*args,**opts)
    m,fees = trial(*args,**opts)
    m.replay(fees)[OUT]
  end

  def test_nested_bindings_and_receiver
    answer = proof("relay(x).length")
    assert_equal Set["::Integer"],answer.types
    assert_equal Set[INPUT],answer.products
    assert_equal 3,answer.decisions.size
    assert_includes answer.assumptions,:call_context
  end

  def test_branches_and_defaults
    opts = {params: "x, flag: false",body: "flag ? x : 3"}
    assert_equal Set["::Integer"],proof("choose(x)",**opts).types
    assert_equal Set["::String"],proof("choose(x, flag: true)",**opts).types
    assert_equal Set["::String","::Integer"],proof("choose(x, flag: x)",**opts).types
    assert_equal Set["nil"],proof("choose",params: "x = nil").types
  end

  def test_paid_source_only_at_terminal
    m,fees = trial("choose(x)",input: nil)
    assert_nil m.replay(fees)[OUT]
    assert_equal Set[[:decision,INPUT]],m.replay(fees+[INPUT]).fetch(OUT).types
    assert_nil proof("choose(x).length",input: nil)
  end

  def test_reject_unbound_or_recursive
    assert_nil proof("choose(1)",body: "relay(x)")
    assert_nil proof("choose(1)",late: Set[["Shop","choose"]])
    assert_nil proof("choose(1)",line: 4)
    assert_nil proof("choose(*x)")
    assert_nil proof("choose(1) { break 2 }")
    assert_nil proof("choose(1)",body: "condition ? x : missing")
  end
end
