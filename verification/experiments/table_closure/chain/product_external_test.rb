# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_external"

class ProductExternalTest < Minitest::Test
  OUT = "m:::Shop#buy"
  TOKEN = 'external:[["::Shop",false,"price"],null]'

  def model(late: Set.new,override: false,token: true,pinned: true,aligned: true)
    tree = Prism.parse("class Shop; def buy; price; end; end").value
    loc = ResponseRoute.nodes(tree).grep(Prism::CallNode).first.location
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"],
      "methods"=>{"price"=>["/runbox/gems/shop.rb",1,"price"]}}}
    modules["Branch"] = {"class"=>true,"objects"=>["Branch","Shop"],"methods"=>{"price"=>0}} if override
    pins = Object.new
    pins.define_singleton_method(:pinned_source) { |_| pinned ? ["shop","shop.rb"] : :unknown }
    pins.define_singleton_method(:gem_contract) { |*| :unknown }
    scan = Chain::ProductExternal.new({"constants"=>["Shop"],"modules"=>modules},late)
    scan.setup(tree,[[2,"/shop.rb",0]],pins)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :external_call)
    g.add(TOKEN,:contract,stop: :outside)
    app = Chain::ProductBaseline.new([g,[OUT],token ? [TOKEN] : [],[],[]],{OUT=>[:untyped,nil]})
    site = [["::Shop",false,"buy"],:call_node,loc.start_offset,loc.end_offset]
    scan.apply_external(app,g,{},aligned ? {OUT=>[[g.rows.fetch(OUT).first,site]]} : {})
  end

  def test_pinned_definition_still_needs_the_return_contract
    app = model
    assert_empty app.replay([])
    proof = app.replay([TOKEN]).fetch(OUT)
    assert_equal Set[[:decision,TOKEN]],proof.types
    assert_includes proof.assumptions,:fixed_definitions
    assert_equal Set[TOKEN],proof.decisions
  end

  def test_late_shadow_unpinned_and_missing_evidence
    [model(late: Set[["Shop","price"]]),model(override: true),model(pinned: false),
     model(token: false),model(aligned: false)].each { |m| assert_empty m.requirements.fetch(OUT) }
  end

  def construct(late)
    tree = Prism.parse("class Shop; def buy; Shop.new; end; end").value
    call = ResponseRoute.nodes(tree).grep(Prism::CallNode).first
    shop = {"class"=>true,"itself"=>["<Shop>","Class"],"own"=>{},"objects"=>["Shop"]}
    mods = {"Shop"=>shop,"Class"=>{"methods"=>{"new"=>0}}}
    scan = Chain::ProductExternal.new({"constants"=>["Shop"],"modules"=>mods},late)
    scan.setup(tree,[[2,"/shop.rb",0]],nil)
    g = Chain::Graph.new
    g.add(OUT,:return,stop: :external_constructor)
    app = Chain::ProductBaseline.new([g,[OUT],[],[],[]],{OUT=>[:untyped,nil]})
    site = [["::Shop",false,"buy"],call.type,call.location.start_offset,call.location.end_offset]
    scan.apply_external(app,g,{},OUT=>[[g.rows.fetch(OUT).first,site]])
  end

  def test_constructor_requires_stable_class_new
    assert_equal Set["::Shop"],construct(Set.new).replay([]).fetch(OUT).types
    assert_empty construct(Set[["Shop","new"]]).replay([])
  end
end
