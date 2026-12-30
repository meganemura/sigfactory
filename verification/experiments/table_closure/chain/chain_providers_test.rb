# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "chain_providers"

class ChainProvidersTest < Minitest::Test
  def trial(seed,call:"item.price",body:"unknown",late:Set.new,ground:nil)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{call}; end
          def item; #{body}; end
        end
        class Ticket
          def price; 1; end
        end
        class Pass
          def price; 'free'; end
        end
      SRC
      mods = {"Shop"=>{"find"=>0,"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>0},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.invariant(...) = nil
      def pins.resolve(*args,**opts)
        return [Set["::Ticket","::Pass"],["find"]] if args==["Shop",false,"find",1] && opts[:keywords]==[:active]
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::ChainProviders.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      if ground
        graph.rows[item] = []
        graph.add(item,:literal,literal:ground)
      end
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      scan.cohort = Set[id]
      copy = scan.apply(model)
      fees = copy.prices.select { |_,v| v==:external }.keys
      fees.each { |fee| assert_nil copy.replay(fees-[fee])[id] }
      copy.replay(fees)[id]
    end
  end

  def test_host_union
    proof = trial("::Ticket | ::Pass")
    assert_equal 1,proof.decisions.size
    assert_includes proof.types,"::Integer"
    assert_equal Set["m:::Shop#item"],proof.products
    assert_nil trial("::Ticket | ::Pass",late:Set[["Pass","price"]])
    assert_nil trial("::Ticket | ::Absent")
    assert_nil trial("::Ticket | untyped")
    assert_nil trial("::Pass",call:"item.price.size")
  end

  def test_grounded
    proof = trial(nil,ground:"::Ticket")
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.assumptions,:chain_provider
    assert_nil trial(nil)
  end

  def test_intermediate
    proof = trial(nil,call:"find(1, active: true).price")
    assert_includes proof.assumptions,:rbs
    assert_includes proof.types,"::Integer"
    assert_nil trial(nil,call:"find(1, active: true).price",late:Set[["Pass","price"]])
  end

  def test_nil
    assert_includes trial("::Pass?",call:"item&.price").types,"nil"
    assert_nil trial("::Pass?")
  end
end
