# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "provider_results"
require_relative "declared_bounds"

class DeclaredBoundsTest < Minitest::Test
  A = "m:::Shop#first"
  B = "m:::Shop#second"
  TOKEN = 'external:[["::Base",false,"quote"],null]'

  def trial(engine:Chain::DeclaredBounds,ids:[A,B],first:"quote(1)",second:"quote(2)",late:Set.new,existing:false,pinned:true,contract:nil)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop < Base\n def first; #{first}; end\n def second(value); #{second}; end\nend")
      file = "#{root}/base.rb"
      File.write(file,"class Base\n NAMES = [:quote].freeze; delegate(*NAMES, to: :item)\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| pinned ? [root,file] : :opaque }
      pins.define_singleton_method(:gem_contract) { |*| contract } if contract
      path = "/runbox/app/app/shop.rb"
      methods = {"first"=>[path,2,"first"],"second"=>[path,3,"second"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Base Kernel],"methods"=>methods},
        "Kernel"=>{"methods"=>{"raise"=>0}}, "Base"=>{"class"=>true,"objects"=>["Base"],"methods"=>{"quote"=>["/runbox/gems/base.rb",2,"quote"]}}}
      scan = engine.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      graph.add(TOKEN,:external,stop: :outside) if existing
      model = Chain::ProductBaseline.new([graph,ids,existing ? [TOKEN] : [],[],[]],
        ids.to_h { |id| [id,[:untyped,nil]] })
      scan.cohort = ids.to_set
      scan.apply(model)
    end
  end

  def test_paid
    model = trial
    assert_empty model.replay([])
    assert_equal [A,B],model.replay([TOKEN]).keys
    refute trial(pinned:false).prices.key?(TOKEN)
    refute trial(late:Set[["Base","quote"]]).prices.key?(TOKEN)
    refute trial(ids:[A]).prices.key?(TOKEN)
  end

  def test_contract
    model = trial(contract:[Set["::Integer"],["shop-signature"]])
    assert_equal Set["::Integer"],model.replay([]).fetch(A).types
    refute model.prices.key?(TOKEN)
    assert_empty trial(contract:[Set["untyped"],["shop-signature"]]).replay([])
  end

  def test_literal_names
    scan = Chain::DeclaredBounds.new({"modules"=>{},"constants"=>[]},Set.new)
    names = ->(src) { scan.declarations_at(Prism.parse("class Shop; #{src}; end").value) }
    assert_equal [["::Shop",false,1,["x","x="]]],names.call("attr_accessor :x")
    assert_empty names.call("delegate :x, to: :item, prefix: true")
    assert_empty names.call("A = [:x].freeze; delegate *B, to: :item")
    assert_empty names.call("A = [name].freeze; delegate *A, to: :item")
    assert_empty names.call("if enabled; attr_reader :x; end")
  end
end
