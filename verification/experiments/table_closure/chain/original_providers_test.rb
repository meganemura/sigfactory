# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "original_providers"

class OriginalProvidersTest < Minitest::Test
  def trial(expr,late:Set.new,line:3)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; sale; end\n def cost; #{expr}; end\n alias sale cost\nend")
      path = "/runbox/app/app/shop.rb"
      methods = {"run"=>[path,2,"run"],"sale"=>[path,3,"cost"],"cost"=>[path,line,"cost"]}
      table = {"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}},"constants"=>["Shop"]}
      Dir.mkdir("#{dir}/.sigfactory")
      File.write("#{dir}/.sigfactory/facts.json",'{"models":[]}')
      scan = Chain::OriginalProviders.new(table,late).index(dir,nil).load_facts(table,dir)
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      graph = Chain::Graph.new
      graph.add(id,:outside,stop: :call_result)
      model = Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]})
      scan.apply(model).replay([])[id]
    end
  end

  def test_identity
    assert_equal Set["::Integer"],trial("1").types
    assert_nil trial("1",line:4)
    assert_nil trial("1",late:Set[["Shop","cost"]])
    assert_nil trial("__callee__")
    assert_nil trial("super")
  end

  def test_declaration
    Dir.mktmpdir do |dir|
      file = "#{dir}/shop.rb"
      File.write(file,"delegate :price, to: :item\ndelegate *names, to: :item\n")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| [dir,file] }
      scan = Chain::OriginalProviders.new({"modules"=>{},"constants"=>[]},Set.new).index(dir,pins)
      path = "/runbox/gems/shop.rb"
      assert scan.named_declaration("Shop",false,[path,1,"price"],"price")
      refute scan.named_declaration("Shop",false,[path,1,"tax"],"tax")
      refute scan.named_declaration("Shop",false,[path,2,"price"],"price")
    end
  end
end
