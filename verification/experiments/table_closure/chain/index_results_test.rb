# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "index_results"

class IndexResultsTest < Minitest::Test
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
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Array"=>{"[]"=>0,"dig"=>0,"fetch"=>0},"Hash"=>{"fetch"=>0}}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::IndexResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      scan.apply(model).replay(seed ? [] : [item])[id]
    end
  end

  def test_nested_and_missing
    proof = trial("::Array[::Array[::Ticket]?]",call:"item.dig(1, -1)")
    assert_equal Set["::Ticket","nil"],proof.types
    assert_equal Set["m:::Shop#item"],proof.products
    assert_equal Set["::Pass","nil"],trial("[::Ticket, ::Pass]",call:"item[-1]").types
    assert_nil trial("::Array[::Ticket]",call:"item[1,2]")
    assert_nil trial("::Array[::Ticket]",call:"item[1]",late:Set[["Array","[]"]])
  end

  def test_hash
    type = "::Hash[::Symbol, ::Ticket]"
    assert_equal Set["::Ticket","::Integer"],trial(type,call:"item.fetch(:key, 0)").types
    assert_nil trial(type,call:"item[:key]")
    assert_nil trial(type,call:"item.fetch(:key) { 1 }")
    assert_nil trial("::Array[::Ticket] | ::Pass",call:"item[0]")
  end
end
