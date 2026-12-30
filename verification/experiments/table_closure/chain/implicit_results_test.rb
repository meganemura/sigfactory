# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "implicit_results"

class ImplicitResultsTest < Minitest::Test
  def trial(kind,late:Set.new,original:"item",macro:0,poly:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      Dir.mkdir("#{dir}/.sigfactory")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; item; end\n attr_reader :item\nend")
      path = "/runbox/app/app/shop.rb"
      owner = "Shop::Generated#{kind}Methods"
      methods = {"run"=>[path,2,"run"]}
      shop = {"class"=>true,"objects"=>["Shop",owner],"methods"=>methods,"itself"=>["Module"]}
      mods = {"Shop"=>shop,"Item"=>{"class"=>true},"Module"=>{"methods"=>{"attr_reader"=>macro}}}
      if kind=="Plain"
        methods["item"] = [path,3,original]
        mods[owner] = {"methods"=>{}}
      else
        file = kind=="Attribute" ? "/active_model/attribute_methods.rb" : "/lib/active_record/associations/builder/association.rb"
        mods[owner] = {"methods"=>{"item"=>[file,1,original]}}
      end
      File.write("#{dir}/macro",kind=="Attribute" ? "ActiveSupport::CodeGenerator.batch(generated_attribute_methods, x)" : 'def #{name}')
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| [dir,"#{dir}/macro"] }
      item = {"name"=>"item","model"=>"Item","collection"=>false,"polymorphic"=>poly,"macro"=>"belongs_to"}
      facts = [{"name"=>"Shop","associations"=>[item],"attributes"=>[{"name"=>"item","reads"=>"::Integer"}]},{"name"=>"Item"}]
      File.write("#{dir}/.sigfactory/facts.json",JSON.generate(models:facts))
      scan = Chain::ImplicitResults.new({"modules"=>mods,"constants"=>["Shop"]},late).index(dir,pins).load_readers(dir)
      id = "m:::Shop#run"
      field = "v:::Shop@item"
      g = Chain::Graph.new
      [id,field].each { |k| g.add(k,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([g,[id,field],[],[],[]],{id=>[:untyped,nil],field=>[:typed,"::String"]})
      scan.apply(model).replay([])[id]
    end
  end

  def test_attribute
    proof = trial("Attribute")
    assert_equal Set["::Integer","nil"],proof.types
    assert_equal 1,proof.products.size
    assert_nil trial("Attribute",original:"_read_attribute_3")
  end

  def test_association
    assert_equal Set["::Item","nil"],trial("Association").types
    assert_nil trial("Association",poly:true)
    assert_nil trial("Association",late:Set[["Shop","item"]])
  end

  def test_plain
    assert_equal Set["::String","nil"],trial("Plain").types
    assert_nil trial("Plain",macro:["/unknown",1,"attr_reader"])
    assert_nil trial("Plain",original:"other")
  end
end
