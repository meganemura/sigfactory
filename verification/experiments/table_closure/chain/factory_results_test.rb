# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "factory_results"

class FactoryResultsTest < Minitest::Test
  def trial(expr,late:Set.new,paid:[],body:"x",offset:0,copy:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
        end
        #{copy ? "module" : "class"} Base
          def #{copy ? "" : "self."}make(x, tag: nil); #{body}; end
          #{copy ? "module_function :make" : ""}
        end
        #{copy ? "class Cart; end" : "class Cart < Base; end"}
      SRC
      path = "/runbox/app/app/shop.rb"
      mods = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Object"=>{"class"=>true},"Class"=>{"methods"=>{"new"=>0}},
        "Cart"=>{"class"=>true,"itself"=>%w[<Cart> <Base> Class],"own"=>{"pick"=>0}},
        "Base"=>{"class"=>!copy,"itself"=>["<Base>"],"own"=>{"make"=>[path,5+offset,"make"]}}
      }
      pins = Object.new
      def pins.resolve(owner,side,msg,n,args,keywords:,intermediate:)
        return unless [owner,side,msg,n,keywords]==["Cart",true,"pick",1,[]]
        [args==["::Integer"] ? Set["::String"] : Set["::String","nil"],["pick"]]
      end
      scan = Chain::FactoryResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      ids = %w[m:::Shop#run m:::Base.make]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      inventory = ids.to_h { |id| [id,[:untyped,nil]] }
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inventory)
      scan.apply(model).replay(paid)[ids.first]
    end
  end

  def test_actual
    assert_equal Set["::Integer"],trial("Cart.make(1)").types
    assert_equal Set["::Symbol"],trial("Cart.make(1,tag: :red)",body:"tag").types
    assert_nil trial("Cart.make(1,2)")
    assert_nil trial("Cart.make(1)",offset:1)
    assert_nil trial("Cart.make(1)",late:Set[["Cart","make"]])
    assert_equal Set["::Cart"],trial("Cart.new(1)").types
  end

  def test_module_copy
    assert_equal Set["::Integer"],trial("Base.make(1)",copy:true).types
    assert_nil trial("Base.make(1)",copy:true,offset:1)
  end

  def test_signature
    proof = trial("Cart.pick(1)")
    assert_equal Set["::String"],proof.types
    assert_includes proof.assumptions,:rbs
    assert_equal Set["::String","nil"],trial("Cart.pick(other)").types
    assert_nil trial("Cart.pick(*xs)")
  end

  def test_fallback
    paid = ["m:::Base.make"]
    assert_nil trial("Cart.make(1)",body:"unknown")
    proof = trial("Cart.make(1)",body:"unknown",paid:paid)
    assert_equal Set[[:decision,paid.first]],proof.types
    assert_nil trial("Cart.make(1,2)",body:"unknown",paid:paid)
  end
end
