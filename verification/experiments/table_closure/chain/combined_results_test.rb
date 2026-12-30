# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "combined_results"

class CombinedResultsTest < Minitest::Test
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
        "Cart"=>{"class"=>true,"itself"=>%w[<Cart> <Base> Class],"own"=>{"pick"=>0,"fetch"=>0}},
        "Base"=>{"class"=>!copy,"itself"=>["<Base>"],"own"=>{"make"=>[path,5+offset,"make"]}}
      }
      pins = Object.new
      def pins.resolve(owner,side,msg,n,args,keywords:,intermediate:)
        return unless %w[pick fetch].include?(msg) && [owner,side,n,keywords]==["Cart",true,1,[]]
        [args==["::Integer"] ? Set["::String"] : Set["::String","nil"],["pick"]]
      end
      scan = Chain::CombinedResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      ids = %w[m:::Shop#run m:::Base.make]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      inventory = ids.to_h { |id| [id,[:untyped,nil]] }
      scan.cohort = Set[ids.first]
      model = Chain::ProductBaseline.new([graph,ids,[],[],[]],inventory)
      scan.apply(model).replay(paid)[ids.first]
    end
  end

  def test_binding
    proof = trial("Cart.make(1, tag: :blue)",body:"tag")
    assert_equal Set["::Symbol"],proof.types
    assert_includes proof.assumptions,:factory_binding
    assert_includes proof.assumptions,:keyword_binding
    assert_nil trial("Cart.make(1, tag: :blue)",body:"tag",late:Set[["Base","make"]])
    assert_nil trial("Cart.make(1)")
  end

  def test_collection_and_assignment
    assert_equal Set["::Array[::Integer]"],trial("[Cart.make(1)]").types
    assert_nil trial("xs=[Cart.make(1)]; xs << false; xs")
    assert_nil trial("[Cart.make(1), unknown]")
    assert_equal Set["::Integer"],trial("x=Cart.make(1); x").types
  end

  def test_caller_frames
    proof = trial("Cart.make(1,tag:Cart.make(2,tag:'x'))",body:"tag")
    assert_equal Set["::String"],proof.types
    assert_nil trial("Cart.make(1,tag:Cart.make(2,tag:unknown))",body:"tag")
  end

  def test_dispatch_fallback
    proof = trial("x=Cart.fetch(1); [x]")
    assert_equal Set["::Array[::String]"],proof.types
    assert_includes proof.assumptions,:rbs
    assert_nil trial("x=Cart.fetch(1); [x]",late:Set[["Cart","fetch"]])
    assert_nil trial("x=Cart.make(1); [x.fetch(:unknown)]")
  end
end
