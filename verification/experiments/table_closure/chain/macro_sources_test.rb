# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "macro_sources"
require_relative "joint_calls"

class MacroSourcesTest < Minitest::Test
  def trial(kind,engine:Chain::MacroSources::Returns,expr:"item",late:Set.new,original:"item",macro:0,poly:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      Dir.mkdir("#{dir}/.sigfactory")
      File.write("#{dir}/app/shop.rb","class Shop\n def run; #{expr}; end\n attr_reader :item\nend")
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
      scan = engine.new({"modules"=>mods,"constants"=>["Shop"]},late).index(dir,pins).load_facts({"modules"=>mods,"constants"=>["Shop"]},dir)
      id = "m:::Shop#run"
      scan.cohort = Set[id]
      scan.registry = Struct.new(:premises).new({}) if scan.respond_to?(:registry=)
      field = "v:::Shop@item"
      g = Chain::Graph.new
      [id,field].each { |k| g.add(k,:outside,stop: :call_result) }
      model = Chain::ProductBaseline.new([g,[id,field],[],[],[]],{id=>[:untyped,nil],field=>[:typed,"::String"]})
      scan.apply(model).replay([])[id]
    end
  end

  def test_ordered_generated_read
    run = ->(expr) { trial("Attribute",engine:Chain::JointCalls::Returns,expr:expr) }
    proof = run.call("a=item; a")
    assert_equal Set["::Integer","nil"],proof.types
    assert_includes proof.assumptions,:ordered_slice
    assert_includes proof.assumptions,:macro_source
    assert_nil run.call("a=item; a=unknown; a")
    assert_nil run.call("a=item; a=unknown if flag; a")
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

  def test_pinned_query
    Dir.mktmpdir do |root|
      files = {"querying"=>"QUERYING_METHODS = [:first].freeze\ndelegate(*QUERYING_METHODS, to: :all)",
        "scoping/named"=>"def all; end","relation/finder_methods"=>"def first(limit=nil); end"}
      files.each do |name,src|
        path = "#{root}/active_record/#{name}.rb"
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path,src)
      end
      pins = Object.new
      def pins.pinned_source(path) = ["gem",path]
      query = ["ActiveRecord::Querying",false,["#{root}/active_record/querying.rb",2,"first"]]
      mods = {"Shop"=>{"objects"=>["Shop","ActiveRecord::Base"],"itself"=>["ActiveRecord::Scoping::Named::ClassMethods"]},
        "ActiveRecord::Scoping::Named::ClassMethods"=>{"methods"=>{"all"=>["#{root}/active_record/scoping/named.rb",1,"all"]}},
        "Shop::ActiveRecord_Relation"=>{"objects"=>["ActiveRecord::FinderMethods","ActiveRecord::Relation"]},
        "ActiveRecord::FinderMethods"=>{"methods"=>{"first"=>["#{root}/active_record/relation/finder_methods.rb",1,"first"]}}}
      scan = Chain::MacroSources::Returns.new({"modules"=>mods,"constants"=>[]},Set.new).index(root,pins)
      scan.instance_variable_set(:@events,{nil=>[]})
      scan.instance_variable_set(:@needs,Set.new)
      call = ->(text) { Prism.parse(text).value.statements.body.first }
      assert_equal ["::Shop","nil"],scan.query_source("Shop",call.call("first"),query)
      assert_nil scan.query_source("Shop",call.call("first(2)"),query)
      mods["ActiveRecord::FinderMethods"]["methods"]["first"] = 0
      assert_nil scan.query_source("Shop",call.call("first"),query)
    end
  end
end
