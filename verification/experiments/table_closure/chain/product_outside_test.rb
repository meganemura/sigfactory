# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "product_outside"

class ProductOutsideTest < Minitest::Test
  OUT = "m:::Shop#buy"
  PRICE = "m:::Shop#price"

  def trial(code: "price(1)",line: 2,late: Set.new,row: [:typed,"::String"],extra: "",owner: "Shop")
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root,"lib"))
      File.write(File.join(root,"lib","store.rb"),"class #{owner}\n private def price(x); x.to_s; end\n #{extra}\nend")
      tree = Prism.parse("class Shop\n def buy; #{code}; end\nend").value
      modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
        "price"=>["/runbox/app/lib/store.rb",line,"price"]}},
        "String"=>{"class"=>true,"objects"=>["String"],"methods"=>{"length"=>0}}}
      pins = Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
      scan = Chain::ProductOutside.new({"modules"=>modules,"constants"=>modules.keys},late)
      scan.setup(tree,[[3,"/app/shop.rb",0]],pins)
      call = ResponseRoute.nodes(tree).grep(Prism::CallNode).first
      g = Chain::Graph.new
      g.add(OUT,:return,stop: :complex_call)
      inv = {OUT=>[:untyped,nil],PRICE=>row}
      model = Chain::ProductBaseline.new([g,[OUT],[],[],[]],inv)
      site = [["::Shop",false,"buy"],call.type,call.location.start_offset,call.location.end_offset]
      app = scan.apply_outside(model,g,{}, {OUT=>[[g.rows.fetch(OUT).first,site]]},inv,root: root)
      assert_equal Set[OUT],app.targets
      assert_equal Set[OUT],app.slots
      assert_empty model.seeds
      fees = app.prices.select { |_,v| v == :review }.keys
      fees.each { |fee| assert_empty app.replay(fees - [fee]) }
      app.replay(fees)[OUT]
    end
  end

  def test_fixed_source_and_premises
    result = trial
    assert_equal Set["::String"],result.types
    assert_equal Set["outside:" + PRICE],result.products
    assert_includes result.assumptions,:fixed_definitions
    answer = trial(code: "price(1).length")
    assert_equal Set["::Integer"],answer.types
    assert_includes answer.assumptions,:rbs
    assert_equal 2,answer.decisions.size
  end

  def test_no_name_only_matches
    assert_nil trial(line: 3)
    assert_nil trial(owner: "Branch")
    assert_nil trial(code: "price")
    assert_nil trial(late: Set[["Shop","price"]])
    assert_nil trial(extra: "def price(y); nil; end")
    [[:interface,"_Value"],[:void,nil],[:typed,"::Object"],[:typed,"::Array[untyped]"]].each do |row|
      assert_nil trial(row: row)
    end
  end
end
