# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "feedback_results"

class FeedbackResultsTest < Minitest::Test
  def trial(seed,late:Set.new,paid:["review:item"])
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; item.price; end
          def item; unknown; end
        end
        class Ticket
          def price; 1; end
        end
        class Pass
          def price; 'free'; end
        end
      SRC
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::FeedbackResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      src = "m:::Shop#original"
      fee = "review:item"
      graph.add(id,:outside,stop: :call_result)
      graph.add(item,:return,source:src,requires:[:rbs])
      graph.add(item,:gate,source:fee)
      graph.add(fee,:review,stop: :outside)
      graph.add(src,:outside,stop: :outside)
      inv = {id=>[:untyped,nil],item=>[:untyped,nil],src=>[:typed,seed]}
      model = Chain::ProductBaseline.new([graph,inv.keys,[],[fee],[]],inv)
      result = scan.apply(model,paid)
      refute result.replay([item]).key?(id)
      refute result.seeds.key?(item)
      result.replay(paid)[id]
    end
  end

  def test_retained_proof
    proof = trial("::Ticket | ::Pass")
    assert_equal Set["::Integer","::String"],proof.types
    assert_equal Set["review:item"],proof.decisions
    assert_equal Set["m:::Shop#original"],proof.products
    assert_includes proof.assumptions,:fixed_definitions
    assert_includes proof.assumptions,:rbs
    assert_includes proof.assumptions,:derived_receiver
    assert_nil trial("::Ticket | ::Pass",late:Set[["Pass","price"]])
    assert_nil trial("::Ticket",paid:["m:::Shop#item"])
    assert_nil trial("::Ticket | untyped")
  end

  def test_detached_binders
    assert_equal :excluded,Chain::ProductBaseline.category([:typed,"::Array[Element]"])
    assert_equal :excluded,Chain::ProductBaseline.category([:typed,"Element"])
    assert_equal :product,Chain::ProductBaseline.category([:typed,"::Shop::Element"])
    assert_nil trial("Element")
  end

  def test_legacy_inventory
    graph = Chain::Graph.new
    source = "m:::Shop#identity"
    target = "m:::Shop#copy"
    graph.add(source,:outside,stop: :outside)
    graph.add(target,:return,source:source)
    inventory = {source=>[:typed,"::Ticket"],target=>[:untyped,nil]}
    old = Chain::ProductBaseline.new([graph,inventory.keys,[],[],[]],inventory)
    old.seeds[source] = "Element"
    old.graph.rows[source] = [old.graph.rows[source].first.with(literal:"Element")]
    clean = Chain::FeedbackResults.sanitize(old)
    assert_equal Set[target],clean.targets
    assert_equal :excluded,clean.status[source]
    assert_empty clean.replay([])
    assert_equal Set["Element"],old.replay([]).fetch(target).types
  end
end
