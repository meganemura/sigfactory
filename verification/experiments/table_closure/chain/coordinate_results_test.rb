# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "coordinate_results"

class CoordinateResultsTest < Minitest::Test
  def trial(declaration,concern:false,line:5,original:"rate",late:Set.new,file:"shop.rb")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb",<<~SRC)
        class Shop
          def run; Billing.rate; end
        end
        module Billing
          #{declaration}
        end
      SRC
      path = "/runbox/app/app/shop.rb"
      methods = {"rate"=>["/runbox/app/app/#{file}",line,original]}
      mods = {
        "Shop"=>{"class"=>true,"objects"=>%w[Shop Object],"methods"=>{"run"=>[path,2,"run"]}},
        "Object"=>{"class"=>true},
        "Billing"=>{"class"=>false,"itself"=>concern ? ["Billing::ClassMethods"] : ["<Billing>"],"own"=>methods},
        "Billing::ClassMethods"=>{"class"=>false,"objects"=>["Billing::ClassMethods"],"methods"=>methods}
      }
      scan = Chain::CoordinateResults.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,nil)
      id = "m:::Shop#run"
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]&.types
    end
  end

  def test_module_copy
    body = "module_function; def rate; 1; end"
    assert_equal Set["::Integer"],trial(body)
    assert_equal Set["::Integer"],trial("def rate; 1; end; module_function :rate")
    assert_nil trial(body,line:6)
    assert_nil trial(body,original:"other")
    assert_nil trial(body,file:"other.rb")
    assert_nil trial(body,late:Set[["Billing","rate"]])
    assert_nil trial("#{body}; def rate; false; end")
    assert_nil trial("def rate; 1; end")
  end

  def test_concern
    assert_equal Set["::Integer"],trial("class_methods do; def rate; 1; end; end",concern:true)
    assert_nil trial("other do; def rate; 1; end; end",concern:true)
    assert_nil trial("class_methods do; define_method(:rate) { 1 }; end",concern:true)
  end
end
