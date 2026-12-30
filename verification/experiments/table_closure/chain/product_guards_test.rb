# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_guards"

class ProductGuardsTest < Minitest::Test
  OUT = "m:::Shop#buy"
  INPUT = "p:::Shop#buy(item)"
  PINS = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))

  def proof(body,late: Set.new,input: nil,override: false)
    parsed = Prism.parse("class Shop; def buy(item); #{body}; end; end")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{}},
      "String"=>{"class"=>true,"objects"=>%w[String Kernel],"itself"=>%w[<String> Module],
        "own"=>{},"methods"=>{"length"=>0}},
      "Integer"=>{"class"=>true,"objects"=>%w[Integer Kernel],"methods"=>{}},
      "Kernel"=>{"methods"=>{"is_a?"=>0}},"Module"=>{"methods"=>{"==="=>0}}}
    mods["String"]["own"]["==="] = 0 if override
    scan = Chain::ProductGuards.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[1,"/app/shop.rb",0]],PINS)
    call = ResponseRoute.nodes(parsed.value).grep(Prism::CallNode).find { |c| c.name == :length }
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :complex_call)
    g.add(OUT,:return,literal: "::Integer")
    g.add(INPUT,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],INPUT=>input ? [:typed,input] : [:untyped,nil]}
    model = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",false,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    app = scan.apply_guards(model,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]},Set[OUT])
    fees = app.prices.select { |_,kind| kind == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_positive_edges
    ["return 0 unless String === item; item.length",
     "if String === item; item.length; else; 0; end",
     "case item; when String; item.length; else; 0; end"].each do |body|
      result = proof(body)
      assert_equal Set["::Integer"],result.types
      assert_includes result.assumptions,:positive_guard
      assert_equal 2,result.decisions.size
    end
    result = proof("return 0 unless item.is_a?(String); item.length",input: "::String | ::Integer")
    assert_equal Set[INPUT],result.products
  end

  def test_no_bypass
    test = "return 0 unless String === item; item.length"
    assert_nil proof(test,override: true)
    assert_nil proof(test,late: Set[["Module","==="]])
    assert_nil proof("return 0 if String === item; item.length")
    assert_nil proof("if String === item; 0; end; item.length")
    assert_nil proof("return 0 unless String === item; item = 1; item.length")
    assert_nil proof("return 0 unless String === item; each { item = 1 }; item.length")
    assert_nil proof("return 0 unless item.is_a?(String); item.length")
  end
end
