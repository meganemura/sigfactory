# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "product_gem_bodies"

class ProductGemBodiesTest < Minitest::Test
  OUT = "m:::Shop#package"
  INPUT = "p:::Shop#package(x)"

  def proof(expr="choose(x)",body: "x",owner: "Shop",line: 2,pinned: true,late: Set.new,receiver: "")
    Dir.mktmpdir do |dir|
      file = "ruby/3.4.0/gems/store-1/lib/store.rb"
      FileUtils.mkdir_p(File.dirname(File.join(dir,file)))
      File.write(File.join(dir,file),"class #{owner}\n  def #{receiver}choose(x); #{body}; end\nend\n")
      pins = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT),
        gems: dir,pins: pinned ? Set["store-1"] : Set.new)
      tree = Prism.parse("class Shop\n  def package(x); #{expr}; end\nend")
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
        "choose"=>["/runbox/gems/#{file}",line,"choose"]}},
        "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}}}
      scan = Chain::ProductGemBodies.new({"modules"=>mods,"constants"=>mods.keys},late)
      scan.setup(tree.value,[[4,"/shop.rb",0]],pins)
      call = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).first
      g = Chain::Graph.new
      g.add(OUT,:return,stop: :complex_call)
      g.add(INPUT,:pass,stop: :outside)
      inv = {OUT=>[:untyped,nil],INPUT=>[:typed,"::String"]}
      m = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
      site = [["::Shop",false,"package"],call.type,call.location.start_offset,call.location.end_offset]
      app = scan.apply_gems(m,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]},Set[OUT])
      fees = app.prices.select { |_,kind| kind == :review }.keys
      fees.each { |fee| assert_empty app.replay(fees - [fee]) }
      app.replay(fees)[OUT]
    end
  end

  def test_gem_returns
    answer = proof
    assert_includes answer.assumptions,:pinned_gem_body
    assert_equal Set[INPUT],answer.products
    assert_equal Set["::String"],answer.types
    assert_equal Set["::Integer"],proof(body: "1").types
    nested = proof(body: "x.length")
    assert_equal Set["::Integer"],nested.types
    assert_equal 2,nested.decisions.size
  end

  def test_uncertain_source
    assert_nil proof(owner: "Store")
    assert_nil proof(receiver: "self.")
    assert_nil proof(line: 3)
    assert_nil proof(pinned: false)
    assert_nil proof(late: Set[["Shop","choose"]])
    assert_nil proof(body: "@x")
    assert_nil proof(body: "choose(x)")
  end
end
