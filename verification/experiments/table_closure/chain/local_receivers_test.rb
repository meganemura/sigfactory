# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "local_receivers"

class LocalReceiversTest < Minitest::Test
  def trial(seed,call:"item.price",body:"unknown",late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run(input); #{call}; end
          def item; #{body}; end
        end
        class Ticket
          def price; 1; end
        end
        class Pass
          def price; 'free'; end
        end
      SRC
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Integer"=>{"price"=>0},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Integer",false,"price",0]
      end
      scan = Chain::LocalReceivers.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "p:::Shop#run(input)"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      copy = scan.apply(model,[])
      @sites = scan.sites.fetch(id)
      copy.replay([])[id]
    end
  end

  def test_use_before_exit
    assert_nil trial("::Ticket",call:"input.price; unknown")
    assert_equal ["::Ticket"],@sites.first.last
    proof = trial("::Ticket | ::Pass",call:"x=input; x.price")
    assert_equal Set["::Integer","::String"],proof.types
    assert_equal Set["p:::Shop#run(input)"],proof.products
    assert_nil trial("::Ticket | ::Pass",call:"input.price",late:Set[["Pass","price"]])
  end

  def test_reassignments
    assert_nil trial("::Ticket",call:"input = unknown if flag; input.price")
    assert_nil trial("::Ticket",call:"each { input = unknown }; input.price")
    assert_nil trial("::Ticket",call:"each { |input| input.price }; unknown")
    refute_kind_of Array,@sites.first.last
    assert_nil trial("::Ticket",call:"binding; input.price")
    assert_nil trial(nil,call:"input.price")
  end

  def test_stable_parameter
    proof = trial("::Ticket",call:"while flag; log; end; input.price")
    assert_equal Set["::Integer"],proof.types
    assert_nil trial("::Ticket",call:"while flag; input=other; end; input.price")
  end

  def test_dominating_store
    assert_equal Set["::Integer"],trial(nil,call:"x=1; while flag; log; end; x.price").types
    assert_nil trial(nil,call:"x=1 if ok; while flag; log; end; x.price")
    refute_kind_of Array,@sites.first.last
    assert_nil trial(nil,call:"x=1; while flag; x=other; end; x.price")
    refute_kind_of Array,@sites.first.last
  end
end
