# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "constant_transfers"

class ConstantTransfersTest < Minitest::Test
  def trial(expr,extra:[],later:[],late:Set.new,source:"")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
          def pass(x); x; end
        end
        module Billing
          def self.rate; 1; end
        end
        #{source}
      SRC
      path = "/runbox/app/app/shop.rb"
      modules = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Base Object],"methods"=>{"run"=>[path,2,"run"],"pass"=>[path,3,"pass"]}},
        "Object"=>{"class"=>true},"Base"=>{"class"=>true},
        "Billing"=>{"class"=>false,"objects"=>["Billing"],"itself"=>["<Billing>"],"own"=>{"rate"=>[path,6,"rate"]}},
        "Billing::Bill"=>{"class"=>true,"itself"=>["Class"]},
        "Class"=>{"class"=>true,"methods"=>{"new"=>0}}
      }
      table = {"modules"=>modules,"constants"=>modules.keys,"others"=>extra,"later"=>later}
      scan = Chain::ConstantTransfers.new(table,late).index(root,nil)
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_singleton
    assert_equal Set["::Integer"],trial("Billing.rate")
    assert_equal Set["singleton(::Billing)"],trial("pass(Billing)")
    assert_equal Set["::Integer"],trial("pass(Billing).rate")
    assert_equal Set["::Billing::Bill"],trial("k = pass(Billing::Bill); k.new")
    assert_nil trial("pass(Billing).rate",extra:["Shop::Billing"])
    assert_nil trial("pass(Billing).rate",source:"Shop.const_set(:Billing,nil)")
    assert_nil trial("pass(Billing).rate",late:Set[["Billing","rate"]])
    assert_nil trial("pass(flag ? Billing : unknown).rate")
  end
end
