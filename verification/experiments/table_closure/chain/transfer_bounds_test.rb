# frozen_string_literal: true

require "minitest/autorun"
require_relative "transfer_bounds"

class TransferBoundsTest < Minitest::Test
  INPUT = "p:::Shop#run(x)"
  OUTPUT = "m:::Shop#run"
  FIELD = "v:::Shop@item"
  DEST = "p:::Shop#save(item)"

  def trial(body,line: 2,default: "")
    tree = Prism.parse("class Shop\n def run(x); #{body}; end\n def save(item#{default}); end\nend")
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>{
      "run"=>["/runbox/app/shop.rb",line,"run"],"save"=>["/runbox/app/shop.rb",3,"save"]}}}
    scan = Chain::TransferBounds.new({"modules"=>mods,"constants"=>mods.keys},Set.new)
    scan.setup(tree.value,[[5,"/shop.rb",0]],nil)
    ids = [INPUT,OUTPUT,FIELD,DEST]
    g = Chain::Graph.new
    ids.each { |id| g.add(id,:unknown,stop: :outside) }
    m = Chain::ProductBaseline.new([g,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] })
    scan.apply_consumers(m)
  end

  def test_distinct_arms_and_charges
    app = trial("if x; @item=x; else; return x; end")
    costs = app.prices.select { |_,kind| kind==:review }.keys + [OUTPUT,FIELD]
    assert_equal 3,costs.size
    costs.each { |fee| refute app.replay(costs-[fee]).key?(INPUT) }
    assert_equal Set[[:decision,OUTPUT],[:decision,FIELD]],app.replay(costs).fetch(INPUT).types
    app = trial("save(x)")
    costs = app.prices.select { |_,kind| kind==:review }.keys + [DEST]
    assert_equal 3,costs.size
    assert_equal Set[[:decision,DEST]],app.replay(costs).fetch(INPUT).types
  end

  def test_no_unsupported_prefix
    [trial("save(x)",default:"= lookup"),trial("x",line:1),trial("fail!; x"),
     trial("if x; x; else; nil; end"),trial("x=nil; x"),trial("run(x)")].each do |app|
      refute app.replay(app.prices.keys-[INPUT]).key?(INPUT)
    end
  end
end
