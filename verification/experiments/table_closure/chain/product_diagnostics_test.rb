# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_diagnostics"

class ProductDiagnosticsTest < Minitest::Test
  OUT = "m:::Shop#buy"
  FIELD = "v:::Shop@value"
  REASON = "untyped because the result of `cost` on line 2 is untyped (the def at shop.rb:2)"

  def replay(body,reason: REASON,late: Set.new,library: nil,pinned: true,field: false)
    tree = Prism.parse("class Shop\n def buy; #{body}; end\nend").value
    info = {"objects"=>["Shop","Catalog"],"class"=>true,"methods"=>{}}
    mods = {"Shop"=>info,"Catalog"=>{"methods"=>{"cost"=>["/runbox/gems/catalog.rb",1,"cost"]}},
            "Integer"=>{"class"=>true,"objects"=>["Integer"]}}
    pins = Object.new
    pins.define_singleton_method(:pinned_source) { |_| pinned ? ["gem","file"] : :missing }
    pins.define_singleton_method(:gem_contract) { |*| :unknown }
    scan = Chain::ProductDiagnostics.new({"constants"=>mods.keys,"modules"=>mods},late)
    scan.setup(tree,[[4,"/shop.rb",0]],pins)
    g = Chain::Graph.new
    id = field ? FIELD : OUT
    g.add(id,field ? :write : :return,stop: :external_call)
    model = Chain::ProductBaseline.new([g,[id],[],[],[]],{id=>[:untyped,nil]})
    rows = library ? [{"owner"=>"::Catalog","singleton"=>false,"name"=>"cost","type"=>library}] : []
    scan.apply_hints(model,g,{id=>reason},rows)
  end

  def test_both_exits_and_both_charges
    m = replay("flag ? cost : 1")
    assert_equal 1,m.prices.values.count(:external)
    fee = m.prices.key(:review)
    type = m.prices.key(:external)
    assert_empty m.replay([fee])
    assert_empty m.replay([type])
    answer = m.replay([fee,type]).fetch(OUT)
    assert_equal Set["::Integer",[:decision,type]],answer.types
    assert_includes answer.assumptions,:external_coverage
  end

  def test_diagnostic_alone_never_supplies_a_type
    [replay("cost; 1"),replay("flag ? cost : cost"),replay("cost",pinned: false),
     replay("cost",reason: REASON.sub("line 2","line 3")),replay("cost",late: Set[["Shop","cost"]]),
     replay("cost.to_s")].each { |m| assert_empty m.requirements.fetch(OUT) }
  end

  def test_library_uses_product_provenance
    m = replay("cost",library: "::Integer")
    proof = m.replay([m.prices.key(:review)]).fetch(OUT)
    assert_equal Set["::Integer"],proof.types
    assert_equal 1,proof.products.size
    assert_includes proof.assumptions,:product_library
    assert_empty replay("cost",library: "untyped").replay([])
  end

  def test_evidence_at_a_write_does_not_hide_a_second_write
    reason = "the value written at shop.rb:2 is untyped (first unknown: `cost`)"
    model = replay("@value = cost; @value = 2",field: true,reason: reason,library: "::Integer")
    assert_equal Set["::Integer","nil"],model.replay([model.prices.key(:review)]).fetch(FIELD).types
    assert_empty replay("@value = cost; @value = other",field: true,reason: reason).requirements.fetch(FIELD)
  end
end
