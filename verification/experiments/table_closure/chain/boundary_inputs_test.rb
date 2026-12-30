# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "boundary_inputs"

class BoundaryInputsTest < Minitest::Test
  def trial(expressions,extra:{})
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      Dir.mkdir("#{root}/.sigfactory")
      File.write("#{root}/.sigfactory/facts.json",'{"models":[]}')
      methods = {}
      rows = expressions.map.with_index do |expr,i|
        name = "read#{i}"
        methods[name] = ["/runbox/app/app/shop.rb",2+i,name]
        "def #{name}(x); #{expr}; end"
      end
      File.write("#{root}/app/shop.rb",["class Shop",*rows,"end"].join("\n"))
      table = {"modules"=>{"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}},"constants"=>["Shop"]}
      ids = methods.keys.map { |name| "m:::Shop##{name}" }
      scan = Chain::BoundaryInputs::Returns.new(table,Set.new).index(root,nil).load_facts(table,root)
      scan.registry = Struct.new(:premises).new({})
      scan.cohort = ids.to_set
      graph = Chain::Graph.new
      ids.each { |id| graph.add(id,:outside,stop: :unknown_input) }
      scan.apply(Chain::ProductBaseline.new([graph,ids+extra.keys,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] }.merge(extra)))
    end
  end

  def test_excluded_inputs_have_no_free_type
    id = "p:::Shop#read0(x)"
    [[:interface,"::_Size"],[:typed,"::Object"],nil].each do |row|
      m = trial(["x"],extra:{id=>row})
      assert_empty m.replay([])
      token = "boundary:"+id
      proof = m.replay([token]).values.fetch(0)
      assert_equal Set[[:decision,token]],proof.types
      assert_empty proof.products
    end
  end

  def test_shared_storage
    m = trial(["@item","@item","@other"])
    assert_empty m.replay([])
    assert_equal 2,m.prices.values.count(:external)
    out = m.replay(["v:::Shop@item"])
    assert_equal 2,out.size
    assert_equal Set["nil",[:decision,"v:::Shop@item"]],out.values.first.types
  end

  def test_parameters_are_distinct_and_not_dispatchable
    m = trial(["x","x","x.name"])
    assert_equal 2,m.prices.values.count(:external)
    assert_equal ["m:::Shop#read0"],m.replay(["p:::Shop#read0(x)"]).keys
  end
end
