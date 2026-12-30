# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "active_bodies"

class ActiveBodiesTest < Minitest::Test
  def trial(source,late:Set.new,original:"price",line:3,extension:false)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      file = "/runbox/app/app/shop.rb"
      File.write("#{root}/app/shop.rb","module Offers\n def run; price; end\n #{source}\nend")
      methods = {"run"=>[file,2,"run"],"price"=>[file,line,original]}
      modules = {"Offers"=>{"objects"=>["Offers"],"methods"=>methods},
        "Shop"=>{"class"=>true,"objects"=>extension ? ["Shop"] : %w[Shop Offers],"methods"=>{},
          "itself"=>extension ? ["<Shop>","Offers"] : [],"own"=>{}}}
      id = "m:::Offers#run"
      scan = Chain::ActiveBodies::Returns.new({"modules"=>modules,"constants"=>modules.keys},late).index(root,nil)
      scan.cohort = Set[id]
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_location
    assert_equal Set["::Integer"],trial("private def price; 1; end")
    assert_nil trial("private def price; 1; end",line:2)
    assert_nil trial("private def price; 1; end",original:"other")
    assert_nil trial("private def price; 1; end",late:Set[["Offers","price"]])
    assert_nil trial("private def price; 1; end; private def price; false; end")
    assert_nil trial("define_method(:price) { 1 }")
  end

  def test_extension
    assert_equal Set["::Integer"],trial("def price; 1; end",extension:true)
    assert_nil trial("def price; 1; end",extension:true,late:Set[["Shop","run"]])
  end
end
