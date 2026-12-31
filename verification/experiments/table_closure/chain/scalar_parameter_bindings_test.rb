# frozen_string_literal: true

require "minitest/autorun"
require_relative "scalar_parameter_bindings"

class ScalarParameterBindingsTest < Minitest::Test
  def trial(params,call_expr,extra:"",late:false,stop: :parameter_shape)
    source = <<~RUBY
      class Shop
        def take(#{params})
          x
        end
        def run
          #{call_expr}
        end
        #{extra}
      end
    RUBY
    tree = Prism.parse(source)
    assert tree.success?
    methods = {
      "take"=>["/runbox/app/shop.rb",2,"take"],
      "run"=>["/runbox/app/shop.rb",5,"run"]
    }
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::ScalarParameterBindings.new({"constants"=>modules.keys,"modules"=>modules},
      late ? Set[["Shop","take"]] : Set.new)
    scan.prepare(tree.value,[[source.lines.size+1,"/shop.rb",0]])
    id = "p:::Shop#take(x)"
    g = Chain::Graph.new
    g.add(id,:pass,stop: stop)
    inv = {id=>[:untyped,nil],"m:::Shop#run"=>[:typed,"::String"]}
    model = scan.apply(Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv),stops:[stop])
    fees = model.prices.select { |_,v| v==:review }.keys
    assert_nil model.replay([])[id]
    model.replay(fees)[id]
  end

  def test_scalar_parameter_bindings
    proof = trial("x:", "take(x: \"ok\")")
    assert_equal Set["::String"],proof.types
    assert_equal Set["::Integer"],trial("x: 1", "take").types
    assert_equal Set["::String","::Integer"],trial("x: 1", "take(x: \"a\"); take").types
    assert_equal Set["::Shop"],trial("x, &blk", "take(self)").types
    assert_equal Set["::String"],trial("x", "other.take(\"ok\")",stop: :no_visible_call).types
    assert_equal Set["::String","::Integer"],trial("x:", "take(x: \"a\" || 1)").types
    assert_equal Set["::String","nil"],trial("x:", "v = \"a\"; take(x: (v if flag))").types
    assert_nil trial("x:", "take(x: \"ok\")",extra:"before_action :take")
    assert_nil trial("x:", "take(x: \"ok\")",late:true)
    assert_nil trial("*x", "take(1, 2)")
  end
end
