# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_consensus"

class ProductConsensusTest < Minitest::Test
  OUT = "m:::Shop#total"
  INPUT = "p:::Shop#total(item)"
  FIRST = "m:::Book#price"
  SECOND = "m:::Disc#price"

  def trial(type: "::Sale",late: Set.new,missing: false,second: "::String")
    tree = Prism.parse(<<~SRC)
      module Sale; end
      class Shop
        def total(item); item.price; end
      end
      class Book
        def price; 1; end
      end
      class Disc
        def price; "item"; end
      end
    SRC
    assert tree.success?
    mods = {"Sale"=>{"class"=>false,"methods"=>{}},
      "Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{}}}
    {"Book"=>6,"Disc"=>9}.each do |name,line|
      mods[name] = {"class"=>true,"objects"=>[name,"Sale"],"methods"=>{
        "price"=>["/runbox/app/shop.rb",line,"price"]}}
    end
    mods["Disc"]["methods"].clear if missing
    scan = Chain::ProductConsensus.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[11,"/shop.rb",0]],nil)
    call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).first
    g = Chain::Graph.new
    inv = {OUT=>[:untyped,nil], INPUT=>[:typed,type],FIRST=>[:typed,"::Integer"],
      SECOND=>second ? [:typed,second] : [:untyped,nil]}
    inv.each_key { |id| g.add(id,:return,stop: id == OUT ? :complex_call : :outside) }
    model = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    site = [["::Shop",false,"total"],call.type,call.location.start_offset,call.location.end_offset]
    app = scan.apply_consensus(model,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]})
    fees = app.prices.select { |_,kind| kind == :review }.keys
    assert_empty app.replay([])
    [app,fees,scan]
  end

  def test_module_and_union
    ["::Sale","::Book | ::Disc"].each do |type|
      app,fees,scan = trial(type: type)
      assert_equal 2,scan.widths[OUT]
      assert_equal 1,fees.size
      answer = app.replay(fees).fetch(OUT)
      assert_equal Set[INPUT,FIRST,SECOND],answer.products
      assert_equal Set["::Integer","::String"],answer.types
      assert_includes answer.assumptions,:implementation_union
    end
  end

  def test_unknown_not_erased
    [trial(missing: true),trial(late: Set[["Disc","price"]]),
      trial(type: "::Sale | untyped"),trial(type: "::Sale | ::Absent")].each do |app,fees,_scan|
      assert_empty app.replay(fees)
      assert_empty app.requirements.fetch(OUT)
    end
    _,_,unknown = trial(type: "::Sale | untyped")
    assert_equal 2,unknown.by_name[OUT]
    assert_equal 0,unknown.widths[OUT]
    app,fees = trial(second: nil)
    assert_empty app.replay(fees)
    assert_includes app.replay(fees + [SECOND]).fetch(OUT).types,[:decision,SECOND]
  end
end
