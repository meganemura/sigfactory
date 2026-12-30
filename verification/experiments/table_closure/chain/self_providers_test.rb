# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "provider_results"
require_relative "self_providers"

class SelfProvidersTest < Minitest::Test
  A = "m:::Shop#first"
  B = "m:::Shop#second"
  TOKEN = 'external:[["::Base",false,"quote"],null]'

  def trial(engine:Chain::SelfProviders,ids:[A,B],first:"quote(1)",second:"quote(2)",late:Set.new,existing:false,pinned:true)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop < Base\n def first; #{first}; end\n def second(value); #{second}; end\nend")
      file = "#{root}/base.rb"
      File.write(file,"class Base\n def quote(x); unknown(x); end\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| pinned ? [root,file] : :opaque }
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

  def test_self_bounds
    model = trial(first:"self.quote(1) { break false }")
    assert_empty model.replay([])
    assert_equal [A,B],model.replay([TOKEN]).keys
    assert_includes model.replay([TOKEN])[A].types,"false"
    refute_includes model.replay([TOKEN])[B].types,"false"
    refute trial(first:"quote(1) { break unknown }").prices.key?(TOKEN)
    refute trial(late:Set[["Base","quote"]]).prices.key?(TOKEN)
    refute trial(pinned:false).prices.key?(TOKEN)
  end

  def test_app_slot_is_charged_once
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def first; quote(1) { next 2 }; end\n def second; quote(2); end\n def quote(x); x; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = %w[first second quote].map.with_index { |n,i| [n,[path,i+2,n]] }.to_h
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::SelfProviders.new({"modules"=>mods,"constants"=>mods.keys},Set.new).index(root,nil)
      graph = Chain::Graph.new
      slot = "m:::Shop#quote"
      ids = [A,B,slot]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      scan.cohort = Set[A,B]
      model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] }))
      assert_empty model.replay([])
      assert_equal [A,B],model.replay([slot]).keys
      assert_equal :slot,model.prices.fetch(slot)
    end
  end
end
