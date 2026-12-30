# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "reviewed_receivers"

class ReviewedReceiversTest < Minitest::Test
  def trial(ground,call:"item.price",body:"unknown",late:Set.new)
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
      scan = Chain::ReviewedReceivers.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      if ground
        graph.rows[item] = []
        Array(ground).each { |t| graph.add(item,:literal,literal:t,requires:[:rbs]) }
        graph.add(item,:gate,source:"review:caller")
        graph.add("review:caller",:review,stop: :outside)
      end
      inv = {id=>[:untyped,nil],item=>[:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],["review:caller"],[]],inv)
      scan.cohort = Set[id]
      copy = scan.apply(model)
      fees = copy.prices.select { |_,v| v==:external || v==:review }.keys
      assert_nil copy.replay([item])[id]
      fees.each { |fee| assert_nil copy.replay(fees-[fee])[id] }
      copy.replay(fees)[id]
    end
  end

  def test_demand
    p = trial("::Ticket")
    assert_equal Set["::Integer"],p.types
    assert_equal Set["review:caller"],p.decisions
    assert_includes p.assumptions,:rbs
    assert_nil trial(nil)
    assert_nil trial(["::Ticket","::Absent"])
    assert_nil trial("::Ticket",late:Set[["Ticket","price"]])
  end

  def test_union
    engine = Chain::ReviewedReceivers.allocate
    parse = ->(t) { engine.nominal_arms(RBS::Parser.parse_type(t,require_eof:true)) }
    assert_equal ["::Ticket","nil"],parse.call("(::Ticket & ::Ticket::_New) | nil")
    assert_nil catch(:invalid) { parse.call("::Ticket | untyped") }
    assert_equal Set["nil","::Integer"],trial(["::Ticket","nil"],call:"item&.price").types
    assert_nil trial(["::Ticket","nil"])
  end
end
