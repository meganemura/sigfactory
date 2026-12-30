# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "provider_results"
require_relative "shared_providers"

class ProviderResultsTest < Minitest::Test
  A = "m:::Shop#first"
  B = "m:::Shop#second"
  TOKEN = 'external:[["::Base",false,"quote"],null]'

  def trial(engine:Chain::ProviderResults,ids:[A,B],first:"quote(1)",second:"quote(2)",late:Set.new,existing:false,pinned:true)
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
      scan.apply(model)
    end
  end

  def test_app_slot_is_charged_once
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def first; quote(1); end\n def second; quote(2); end\n def quote(x); x; end\nend")
      path = "/runbox/app/app/shop.rb"
      methods = %w[first second quote].map.with_index { |n,i| [n,[path,i+2,n]] }.to_h
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::SharedProviders.new({"modules"=>mods,"constants"=>mods.keys},Set.new).index(root,nil)
      graph = Chain::Graph.new
      slot = "m:::Shop#quote"
      ids = [A,B,slot]
      ids.each { |id| graph.add(id,:outside,stop: :call_result) }
      model = scan.apply(Chain::ProductBaseline.new([graph,ids,[],[],[]],ids.to_h { |id| [id,[:untyped,nil]] }))
      assert_empty model.replay([])
      assert_equal [A,B],model.replay([slot]).keys
      assert_equal :slot,model.prices.fetch(slot)
    end
  end

  def test_shared_block_provider
    run = ->(body,late=Set.new) { trial(engine:Chain::SharedProviders,first:body,late:late) }
    assert_equal [A,B],run.call("quote(1) { 2 }").replay([TOKEN]).keys
    refute run.call("quote(1) { break 2 }").prices.key?(TOKEN)
    refute run.call("quote(1) { 2 }",Set[["Shop","quote"]]).prices.key?(TOKEN)
  end

  def test_joint_contract
    m = trial
    assert_empty m.replay([])
    assert_equal :external,m.prices.fetch(TOKEN)
    assert_equal [A,B],m.replay([TOKEN]).keys
    assert_equal Set[[:decision,TOKEN]],m.replay([TOKEN])[A].types
    assert_equal [A],trial(existing:true,second:"nil").replay([TOKEN]).keys
  end

  def test_nonreturning_provider
    m = trial(first:"raise 1",second:"raise 2")
    assert_empty m.prices.values.grep(:external)
    assert_empty m.replay([])
    m = trial(first:"flag ? quote(1) : raise(2)")
    assert_equal [A,B],m.replay([TOKEN]).keys
  end

  def test_rejections
    [trial(second:"nil"),trial(late:Set[["Shop","quote"]]),trial(pinned:false),
     trial(second:"quote(2) { break 3 }"),trial(first:"quote(1).itself")].each do |m|
      refute m.prices.key?(TOKEN)
    end
    assert_empty Chain::ProviderResults.shared({a:%w[x y],b:%w[x]}, {})
  end
end
