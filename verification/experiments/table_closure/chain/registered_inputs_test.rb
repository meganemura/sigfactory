# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "registered_inputs"

class RegisteredInputsTest < Minitest::Test
  def trial(text,formal:"value=nil",late:Set.new,pinned:true,extra:"")
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/shop.rb","class Shop\n def handle(#{formal}); end\n #{text}\n #{extra}\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |f| pinned ? [root,f] : :unknown }
      path = "/runbox/app/app/shop.rb"
      mods = {"Shop"=>{"class"=>true,"methods"=>{"handle"=>[path,2,"handle"]},"objects"=>["Shop"],
        "own"=>{},"itself"=>["<Shop>","AbstractController::Callbacks::ClassMethods","ActiveSupport::Rescuable::ClassMethods"]},
        "AbstractController::Callbacks::ClassMethods"=>{"methods"=>{"before_action"=>["/lib/abstract_controller/callbacks.rb",7,"before_action"]}},
        "ActiveSupport::Rescuable::ClassMethods"=>{"methods"=>{"rescue_from"=>["/lib/active_support/rescuable.rb",5,"rescue_from"]}},
        "Module"=>{"methods"=>{"==="=>0}}, "Fault"=>{"itself"=>["<Fault>","Module"],"own"=>{},"objects"=>["Fault","Exception"]}}
      scan = Chain::RegisteredInputs.new({"modules"=>mods,"constants"=>mods.keys},late).index(root,pins)
      graph = Chain::Graph.new
      id = "p:::Shop#handle(value)"
      graph.add(id,:outside,stop: :no_visible_call)
      model = scan.apply(Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]}))
      assert_empty model.replay([])
      model.replay(model.prices.select { |_,v| v==:review }.keys)[id]&.types
    end
  end

  def test_registered
    assert_equal Set["nil"],trial("before_action :handle")
    assert_nil trial("before_action :other, only: :handle")
    assert_nil trial("before_action :handle",formal:"value")
    assert_nil trial("before_action :handle",extra:"def run; handle(1); end")
    assert_nil trial("before_action :handle",late:Set[["Shop","before_action"]])
    assert_nil trial("before_action :handle",pinned:false)
    assert_equal Set["::Fault"],trial("rescue_from ::Fault, with: :handle",formal:"value")
    assert_nil trial("rescue_from ::Fault, with: :handle",formal:"value",late:Set[["Fault","==="]])
    assert_nil trial("rescue_from name, with: :handle",formal:"value")
  end
end
