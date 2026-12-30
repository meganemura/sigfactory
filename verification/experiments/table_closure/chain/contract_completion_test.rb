# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "contract_completion"

class ContractCompletionTest < Minitest::Test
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
      mods = {"Shop"=>{"catalog"=>0,"find"=>0,"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>0},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.invariant(...) = nil
      def pins.resolve(*args,**opts)
        return [Set["::Array"],["catalog"]] if args==["Shop",false,"catalog",0] && opts[:block] && opts[:intermediate]==:dispatch
        return [Set["::Ticket","::Pass"],["find"]] if args==["Shop",false,"find",1] && opts[:keywords]==[:active]
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::ContractCompletion.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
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

  def test_contracts
    proof = trial(nil,call:"catalog { next 1 }.size")
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.assumptions,:rbs
    assert_nil trial(nil,call:"catalog { break unknown }.size")
    assert_nil trial(nil,call:"catalog { break 1 }.size")
    assert_nil trial(nil,call:"catalog { 1 }.size",late:Set[["Array","size"]])
    assert_nil trial(nil,call:"catalog { 1 }.size",late:Set[["Shop","catalog"]])
    assert_nil trial(nil,call:"find(1,active:true).price")
    assert_equal Set["::Integer"],trial("::Ticket").types
    assert_nil trial("::Ticket | untyped")
  end
end
