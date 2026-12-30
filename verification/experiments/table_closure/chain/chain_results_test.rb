# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "chain_results"

class ChainResultsTest < Minitest::Test
  def trial(seed,call:"item.price",body:"unknown",late:Set.new)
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
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Array"=>{"size"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::ChainResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      scan.apply(model).replay(seed ? [] : [item])[id]
    end
  end

  def test_all_hosts_required
    type = "::Ticket | ::Pass"
    proof = trial(type)
    assert_equal Set["::Integer","::String"],proof.types
    assert_equal Set["m:::Shop#item"],proof.products
    assert_nil trial(type,late:Set[["Pass","price"]])
    assert_nil trial("::Ticket | ::Other")
    assert_nil trial("::Ticket | untyped")
    assert_nil trial(nil)
  end

  def test_optional_and_container
    assert_equal Set["::Integer","nil"],trial("::Ticket?",call:"item&.price").types
    assert_nil trial("::Ticket?")
    proof = trial("::Array[::Ticket]",call:"item.size")
    assert_equal Set["::Integer"],proof.types
    assert_includes proof.assumptions,:rbs
    assert_nil trial("::Array[untyped]",call:"item.size")
  end
end
