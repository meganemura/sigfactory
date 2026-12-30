# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_routes"

class ProductRoutesTest < Minitest::Test
  OUT = "p:::Shop#buy(item)"
  SOURCE = "p:::Branch#buy(input)"

  def trial(calls,more: "",late: Set.new,override: false)
    tree = Prism.parse(<<~SRC)
      class Shop
        def buy(item); item; end
        def run; #{calls}; end
      end
      class Branch < Shop
        def buy(input); #{more}; end
      end
    SRC
    assert tree.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Kernel BasicObject],
      "methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}},
      "Kernel"=>{"methods"=>{"send"=>0,"method"=>0,"public_method"=>0,"public_send"=>0}},
      "BasicObject"=>{"methods"=>{"__send__"=>0}},"Method"=>{"objects"=>["Method"],"methods"=>{"call"=>0}}}
    if !more.empty?
      mods["Branch"] = {"class"=>true,"objects"=>%w[Branch Shop Kernel BasicObject],
        "methods"=>{"buy"=>["/runbox/app/shop.rb",6,"buy"]}}
    end
    mods["Shop"]["methods"]["send"] = 0 if override
    scan = Chain::ProductRoutes.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(tree.value,[[8,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    graph.add(OUT,:pass,stop: :parameter_shape)
    graph.add(SOURCE,:pass,stop: :outside)
    inv = {OUT=>[:untyped,nil],SOURCE=>[:typed,"::String"]}
    model = Chain::ProductBaseline.new([graph,inv.keys,[],[],[]],inv)
    app = scan.apply_routes(model,graph)
    fees = app.prices.select { |_,v| v == :review }.keys
    fees.each { |fee| assert_empty app.replay(fees - [fee]) }
    app.replay(fees)[OUT]
  end

  def test_forwarders
    answer = trial("send(:buy, 1); buy('book')")
    assert_equal Set["::Integer","::String"],answer.types
    assert_equal 3,answer.decisions.size
    assert_equal 4,trial("method(:buy).call(1)").decisions.size
    assert_equal Set["::Integer"],trial("public_send('buy', 1)").types
  end

  def test_inherited
    assert_equal Set[SOURCE],trial("",more: "super").products
    assert_equal Set["::Integer"],trial("",more: "super(1)").types
    assert_nil trial("",more: "input = nil; super")
    assert_nil trial("",more: "super",late: Set[["Shop","buy"]])
  end

  def test_unverified
    assert_nil trial("send(:buy, 1)",override: true)
    assert_nil trial("send(:buy, 1)",late: Set[["Kernel","send"]])
    assert_nil trial("method(:buy)")
    assert_nil trial("send(:buy,1); send(name,2)")
    assert_nil trial("before_action(:buy); buy(1)")
    assert_nil trial("send(:buy,*args)")
  end
end
