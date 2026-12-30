# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "effect_results"

class EffectResultsTest < Minitest::Test
  def trial(seed,call:"item.price",body:"unknown",price:"1",formal:"",late:Set.new)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{call}; end
          def item; #{body}; end
        end
        class Ticket
          def price#{formal}; #{price}; end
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
      scan = Chain::EffectResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      id = "m:::Shop#run"
      item = "m:::Shop#item"
      graph = Chain::Graph.new
      [id,item].each { |key| graph.add(key,:outside,stop: :call_result) }
      inv = {id=>[:untyped,nil],item=>seed ? [:typed,seed] : [:untyped,nil]}
      model = Chain::ProductBaseline.new([graph,[id,item],[],[],[]],inv)
      scan.apply(model).replay(seed ? [] : [item])[id]
    end
  end
  def test_callback
    proof = trial("::Array[::Ticket]",call:"item.map { |t| t.price }")
    assert_equal Set["::Array[::Integer]"],proof.types
    assert_includes proof.assumptions,:callback_effect
    assert_equal Set["m:::Shop#item"],proof.products
    assert_nil trial("::Array[::Ticket | ::Pass]",call:"item.map { |t| t.price }",late:Set[["Pass","price"]])
  end

  def test_alias
    src = "item.select { |t| t.price; true }"
    assert_nil trial("::Array[::Ticket]",call:src,price:"@alias.clear; 1")
    assert_nil trial("::Array[::Ticket]",call:src,price:"@alias = nil; 1")
    assert_nil trial("::Array[::Ticket]",call:src,price:"price")
    assert_nil trial("::Array[::Ticket]",call:"item.map { |t| t.price; break 1 }")
  end

  def test_implicit
    %w[it _1].each do |arg|
      expr = "item.map { #{arg}.price }"
      assert_equal Set["::Array[::Integer]"],trial("::Array[::Ticket]",call:expr).types
      assert_nil trial("::Array[::Ticket]",call:expr,price:"@alias.pop; 1")
    end
    assert_nil trial("::Array[::Ticket]",call:"item.map { _2.price }")
  end

  def test_arguments
    call = "item.select { |t| t.price(1) }"
    proof = trial("::Array[::Ticket]",call:call,formal:"(n)",price:"n")
    assert_equal Set["::Array[::Ticket]"],proof.types
    assert_nil trial("::Array[::Ticket]",call:call,formal:"(n)",price:"n.clear")
    assert_nil trial("::Array[::Ticket]",call:"item.select { |t| t.price(@alias.clear) }",formal:"(n)",price:"1")
  end
end
