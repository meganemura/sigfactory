# frozen_string_literal: true

require "minitest/autorun"
require_relative "product_origins"

class ProductOriginsTest < Minitest::Test
  def pins
    @pins ||= Chain::FixedContracts.new(Pathname(RBS::EnvironmentLoader::DEFAULT_CORE_ROOT))
  end

  def block_input(type,body,override: false)
    tree = Prism.parse("class Shop; def run(items); items.each { |x| #{body} }; end; end").value
    modules = {"Shop"=>{"class"=>true,"objects"=>["Shop"]},
      "Array"=>{"class"=>true,"objects"=>["Array"],"methods"=>{"each"=>0}},
      "String"=>{"class"=>true,"objects"=>["String"]}}
    modules["Cart"] = {"class"=>true,"objects"=>["Cart","Array"],"methods"=>{"each"=>0}} if override
    scan = Chain::ProductOrigins.new({"modules"=>modules,"constants"=>modules.keys},Set.new)
    scan.setup(tree,[[2,"/shop.rb",0]],pins)
    source = "p:::Shop#run(items)"
    proof = Chain::ProductBaseline::Proof.new(Set[type],Set.new,Set[:product],Set[source])
    scan.instance_variable_set(:@known,{source=>proof})
    scan.instance_variable_set(:@reviews,Set.new)
    scan.instance_variable_set(:@dependencies,Set.new)
    scan.instance_variable_set(:@written,Set.new)
    scan.instance_variable_set(:@needs,Set.new)
    scan.instance_variable_set(:@signatures,[])
    scan.instance_variable_set(:@key,["::Shop",false,"run"])
    scan.instance_variable_set(:@slices,{})
    read = ResponseRoute.nodes(tree).grep(Prism::LocalVariableReadNode).find { |n| n.name == :x }
    catch(:unknown) { scan.receiver_values(read) }
  end

  def test_scalar_yield_substitution
    assert_equal Set["::String"],block_input("::Array[::String]","x.size")
    assert_nil block_input("::Array[untyped]","x.size")
    assert_nil block_input("::Array[::String]","x = 3; x.size")
    assert_nil block_input("::Array[::String]","x.size",override: true)
  end

  def test_transfer_through_interface_only_parameter
    g = Chain::Graph.new
    g.add("p",:pass,source: "v")
    g.add("v",:write,stop: :outside)
    g.add("out",:return,source: "p")
    inv = {"p"=>[:interface,nil],"v"=>[:typed,"::String"],"out"=>[:untyped,nil]}
    app = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    assert_equal ["v"],app.seeds.keys
    assert_equal Set["out"],app.targets
    assert_equal Set["v"],Chain::OriginFlow.new(app).known.fetch("out").products
    g.add("p",:pass,stop: :no_visible_call)
    app = Chain::ProductBaseline.new([g,inv.keys,[],[],[]],inv)
    refute Chain::OriginFlow.new(app).known.key?("out")
  end
end
