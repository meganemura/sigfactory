# frozen_string_literal: true

require "minitest/autorun"
require_relative "forwarded_inputs"

class ForwardedInputsTest < Minitest::Test
  OUT = "p:::Shop#buy(item)"
  MID = "p:::Shop#forward(x)"

  def trial(wrapper,invocation,late:Set.new)
    source = "class Shop\n def buy(item:); end\n def forward#{wrapper}; end\n def run; #{invocation}; end\nend"
    parsed = Prism.parse(source)
    assert parsed.success?
    methods = {"buy"=>["/runbox/app/shop.rb",2,"buy"],"forward"=>["/runbox/app/shop.rb",3,"forward"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::ForwardedInputs.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[5,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    graph.add(OUT,:pass,stop: :parameter_shape)
    graph.add(MID,:pass,stop: :outside)
    model = Chain::ProductBaseline.new([graph,[OUT,MID],[],[],[]],{OUT=>[:untyped,nil],MID=>[:untyped,nil]})
    m = scan.apply(model)
    fees = m.prices.filter_map { |k,v| k if v==:review }
    fees.each { |fee| refute m.replay(fees-[fee]).key?(OUT) }
    m.replay(fees)[OUT]
  end

  def test_unpack_and_transport
    ["(...); buy(...)","(*a, **kw); buy(*a, **kw)","(*, **); buy(*, **)"].each do |wrapper|
      proof = trial(wrapper,"forward(item: 1); forward(item: 'a')")
      assert_equal Set["::Integer","::String"],proof.types
      assert_equal 2,proof.decisions.size
    end
    assert_equal Set["::Integer"],trial("(x); buy(item:x)","forward(1)").types
  end

  def test_veto
    assert_nil trial("(...); buy(...)","other.forward(item: 1)")
    assert_nil trial("(...); buy(...)","forward(item: 1)",late:Set[["Shop","forward"]])
    assert_nil trial("(*a, **kw); kw.clear; buy(*a, **kw)","forward(item: 1)")
    assert_nil trial("(...); buy(...)","forward(item: 1); forward(**options)")
    assert_nil trial("(...); buy(...)","forward(item: 1); buy(item: external)")
  end
end
