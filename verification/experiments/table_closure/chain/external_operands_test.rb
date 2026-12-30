# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "external_operands"

class ExternalOperandsTest < Minitest::Test
  def trial(exit_expr,arg:"item",late:Set.new,contract:false)
    Dir.mktmpdir do |dir|
      file = File.join(dir,"shop.rb")
      File.write(file,"class Shop\n def wrap(value); #{exit_expr}; end\nend")
      pins = Object.new
      pins.define_singleton_method(:pinned_source) { |_| [dir,file] }
      pins.define_singleton_method(:gem_contract) do |*_,actual:,**_opts|
        contract && actual==["::Shop"] ? [Set["::Shop"],["signature"]] : :no_match
      end
      tree = Prism.parse("class Shop\n def price; other; end\n def buy(item); wrap(#{arg}).price; end\nend").value
      call = ResponseRoute.nodes(tree).grep(Prism::CallNode).find { |n| n.name==:price }
      methods = {"price"=>["/runbox/app/shop.rb",2,"price"],"wrap"=>["/runbox/gems/shop.rb",2,"wrap"]}
      mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
      scan = Chain::ExternalOperands.new({"constants"=>["Shop"],"modules"=>mods},late).setup(tree,[[5,"/shop.rb",0]],pins)
      token = "external:"+JSON.generate([["::Shop",false,"wrap"],nil])
      id,src,target = "m:::Shop#buy","p:::Shop#buy(item)","m:::Shop#price"
      req = [token,"price",:call_node,nil,0,["price"]]
      loc = ->(n) { [n.location.start_offset,n.location.end_offset] }
      site = [req,["::Shop",false,"buy"],loc.call(call.receiver),[loc.call(call)],Set[:unknown]]
      inv = {src=>[:typed,"::Shop"],target=>[:typed,"::Integer"],id=>[:untyped,nil]}
      graph = Chain::Graph.new
      [src,target].each { |k| graph.add(k,:outside,stop: :outside) }
      graph.add(id,:return,source:token,requires:[:free_result])
      fee = Chain::PathPrice.keys(id,0,req,false).first
      graph.add(id,:gate,source:fee)
      model = Chain::ProductBaseline.new([graph,inv.keys,[token],[fee],[]],inv)
      scan.recover(model,graph.rows,id=>[site]).replay([])[id]
    end
  end

  def test_transfer
    proof = trial("value")
    assert_equal Set["::Integer"],proof.types
    assert_equal 2,proof.products.size
    assert_includes trial("unknown",contract:true).assumptions,:rbs
    assert_nil trial("flag ? value : other")
    assert_nil trial("value",arg:"unknown")
    assert_nil trial("value",late:Set[["Shop","wrap"]])
  end
end
