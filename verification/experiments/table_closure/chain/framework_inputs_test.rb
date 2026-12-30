# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "framework_inputs"

class FrameworkInputsTest < Minitest::Test
  INPUT = "p:::Shop#handle(value)"
  def trial(text,extra:"",late:Set.new,pinned:true,shadow:false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/shop.rb","class Shop < Base\n def handle(value); end\n#{extra}\nend")
      file = "#{dir}/base.rb"
      File.write(file,"class Base\n def deliver; #{text}; end\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| pinned ? [dir,file] : :unknown }
      methods = {"handle"=>["/runbox/app/app/shop.rb",2,"handle"]}
      methods["deliver"] = 0 if shadow
      table = {"constants"=>["Shop","Base"],"modules"=>{
        "Shop"=>{"class"=>true,"objects"=>["Shop","Base"],"methods"=>methods},
        "Base"=>{"class"=>true,"objects"=>["Base"],"methods"=>{"deliver"=>["/runbox/gems/base.rb",2,"deliver"]}}
      }}
      scan = Chain::FrameworkInputs.new(table,late).index(dir,pins)
      graph = Chain::Graph.new
      graph.add(INPUT,:outside,stop: :no_visible_call)
      model = Chain::ProductBaseline.new([graph,[INPUT],[],[],[]],{INPUT=>[:untyped,nil]})
      after = scan.apply(model)
      assert_empty after.replay([])
      after.replay(after.prices.select { |_,kind| kind==:review }.keys)[INPUT]
    end
  end

  def test_matching_ancestor
    assert_equal Set["::Shop","::Integer"],trial("handle(self); handle(1)").types
    assert_nil trial("handle(1); handle(other)")
    assert_nil trial("handle(1)",shadow:true)
    assert_nil trial("handle(1)",pinned:false)
    assert_nil trial("handle(1)",late:Set[["Shop","handle"]])
    assert_nil trial("handle(1)",extra:"def run; handle(other); end")
    assert_nil trial("handle(1)",extra:"def run; send(:handle,other); end")
  end
end

class ConstructorInputsTest < Minitest::Test
  INPUT = "p:::Shop#initialize(code)"

  def trial(extra)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/app")
      path = "/runbox/app/app/shop.rb"
      File.write("#{dir}/app/shop.rb","class Shop\n def initialize(code); end\n def self.create; new(:ok); end\nend\n#{extra}")
      info = {"class"=>true,"objects"=>["Shop"],"itself"=>["<Shop>","Class"],
        "methods"=>{"initialize"=>[path,2,"initialize"]},"own"=>{"create"=>[path,3,"create"]}}
      mods = {"Shop"=>info,"Class"=>{"methods"=>{"new"=>0}}}
      scan = Chain::FrameworkInputs.new({"modules"=>mods,"constants"=>mods.keys},Set.new).index(dir,nil)
      catch(:stop) { scan.prove(INPUT) }
    end
  end

  def test_implicit_and_dynamic
    assert_equal ["::Symbol"],trial("other.new")
    assert_equal :indirect_constructor,trial("other.new(thing)")
    assert_equal :indirect_constructor,trial("items.map { |data| new(**data) }")
    assert_equal :unknown_value,trial("Shop.new(thing)")
    assert_equal :raise_constructor,trial("raise Shop, 'bad'")
    assert_equal :exception_constructor,trial("Shop.exception('bad')")
  end
end
