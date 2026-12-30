# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "dual_hosts"

class DualHostsTest < Minitest::Test
  def trial(expr:"cost",late:Set.new,override:false,missing:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","module Offer\n def run; #{expr}; end\nend\nclass Shop\n def cost; 1; end\n def self.cost; false; end\nend")
      path = "/runbox/app/app/shop.rb"
      shop = {"class"=>true,"objects"=>%w[Shop Offer],"itself"=>%w[<Shop> Offer],
        "methods"=>{"cost"=>[path,5,"cost"]},"own"=>{"cost"=>[path,6,"cost"]}}
      shop["own"]["run"]=0 if override
      shop["own"].delete("cost") if missing
      offer = {"class"=>false,"objects"=>["Offer"],"methods"=>{"run"=>[path,2,"run"]}}
      scan = Chain::DualHosts.new({"modules"=>{"Offer"=>offer,"Shop"=>shop},"constants"=>%w[Shop Offer]},late).index(root,nil)
      id = "m:::Offer#run"
      scan.cohort = Set[id]
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_nil_exit_does_not_hide_other_paths
    assert_equal Set["nil","::Integer","false"],trial(expr:"return if flag; cost")
    assert_nil trial(expr:"return if flag; missing")
  end

  def test_both
    assert_equal Set["::Integer","false"],trial
    assert_nil trial(override:true)
    assert_nil trial(missing:true)
    assert_nil trial(late:Set[["Shop","cost"]])
  end
end
