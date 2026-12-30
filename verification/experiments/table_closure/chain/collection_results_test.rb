# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "collection_results"

class CollectionResultsTest < Minitest::Test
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
      mods = {"Shop"=>{"run"=>2,"item"=>3},"Ticket"=>{"price"=>6},"Pass"=>{"price"=>9},"Array"=>{"to_h"=>0,"map"=>0,"compact"=>0,"select"=>0},"Hash"=>{"compact"=>0,"to_h"=>0}}
      mods["Array"]["each"] = 0
      mods["Enumerable"] = {"filter_map"=>0,"flat_map"=>0,"group_by"=>0}
      mods.each do |host,lines|
        methods = lines.to_h { |k,n| [k,n.zero? ? 0 : ["/runbox/app/app/shop.rb",n,k]] }
        mods[host] = {"class"=>true,"objects"=>[host],"methods"=>methods}
      end
      mods["Array"]["objects"] << "Enumerable"
      pins = Chain::FixedContracts.allocate
      def pins.resolve(*args,**opts)
        [Set["::Integer"],["size"]] if args==["Array",false,"size",0]
      end
      scan = Chain::CollectionResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      scan.apply(model).replay(seed ? [] : [item])[id]
    end
  end

  def test_literal
    proof = trial("::Ticket",call:"{list: [1, item]}")
    assert_equal Set["::Hash[::Symbol, ::Array[::Integer | ::Ticket]]"],proof.types
    assert_equal Set["m:::Shop#item"],proof.products
    assert_nil trial(nil,call:"[item]")
    assert_nil trial(nil,call:"[1, *other]")
    assert_nil trial(nil,call:"a=[1]; a << 'x'; a")
    assert_nil trial(nil,call:"[a=[1], a << 'x']")
    assert_nil trial(nil,call:"{}")
  end

  def test_builders
    assert_equal Set["::Array[::String]"],trial(nil,call:"[1].map { |v| 'x' }").types
    assert_equal Set["::Array[::Integer]"],trial(nil,call:"[1,nil].compact").types
    assert_equal Set["::Array[::Ticket]"],trial("::Array[::Ticket]",call:"item.map { |v| v }").types
    assert_nil trial(nil,call:"[1].select { break 2 }")
    assert_nil trial(nil,call:"[1].map { |v| v }",late:Set[["Array","map"]])
    assert_nil trial(nil,call:"[1].map { |v| v='x'; v }")
  end

  def test_pairs
    expected = Set["::Hash[::Symbol, ::Integer]"]
    assert_equal expected,trial(nil,call:"[[:a,1]].to_h").types
    assert_equal expected,trial(nil,call:"[1].to_h { |x| [:a,x] }").types
    assert_equal expected,trial(nil,call:"{a: 1,b: nil}.compact").types
    assert_nil trial(nil,call:"[[:a,1],[:b]].to_h")
    assert_nil trial("::Array[::Integer]",call:"item.select { item << 'x' }")
  end

  def test_enumerable
    assert_equal Set["::Array[::Integer]"],trial(nil,call:"[1].flat_map { |x| [x] }").types
    assert_equal Set["::Array[::Integer]"],trial(nil,call:"[1,nil].filter_map { |x| x }").types
    assert_equal Set["::Hash[::Symbol, ::Array[::Integer]]"],trial(nil,call:"[1].group_by { :k }").types
    assert_nil trial(nil,call:"[1].group_by { :k }",late:Set[["Array","each"]])
  end
end
