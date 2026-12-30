# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "constant_results"

class ConstantResultsTest < Minitest::Test
  def trial(expr,extra:[],later:[],late:Set.new,source:"")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; #{expr}; end
        end
        module Billing
          def self.rate; 1; end
        end
        #{source}
      SRC
      path = "/runbox/app/app/shop.rb"
      modules = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Base Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Object"=>{"class"=>true},"Base"=>{"class"=>true},
        "Billing"=>{"class"=>false,"objects"=>["Billing"],"itself"=>["<Billing>"],"own"=>{"rate"=>[path,5,"rate"]}},
        "Billing::Bill"=>{"class"=>true,"itself"=>["Class"]},
        "Class"=>{"class"=>true,"methods"=>{"new"=>0}}
      }
      table = {"modules"=>modules,"constants"=>modules.keys,"others"=>extra,"later"=>later}
      scan = Chain::ConstantResults.new(table,late).index(root,nil)
      id = "m:::Shop#run"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_module_receiver
    assert_equal Set["::Integer"],trial("Billing.rate")
    assert_nil trial("Billing.rate",late:Set[["Billing","rate"]])
    assert_nil trial("Billing.rate",source:"Shop.const_set(:Billing, nil)")
  end

  def test_lexical_and_absolute
    assert_nil trial("Billing.rate",extra:["Shop::Billing"])
    assert_nil trial("Billing.rate",extra:["Base::Billing"])
    assert_equal Set["::Integer"],trial("::Billing.rate",extra:["Shop::Billing"])
    assert_equal Set["::Billing::Bill"],trial("Billing::Bill.new")
    assert_nil trial("Billing::Bill.new",later:["Billing::Bill"])
    assert_nil trial("Missing::Bill.new")
  end
end
