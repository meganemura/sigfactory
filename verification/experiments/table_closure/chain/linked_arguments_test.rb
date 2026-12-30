# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_arguments"

class LinkedArgumentsTest < Minitest::Test
  def infer(body,links: 1,review: false)
    tree = Prism.parse("class Shop\n def take(x); x; end\n def run; #{body}; end\nend")
    assert tree.success?
    methods = {"take"=>["/runbox/app/shop.rb",2,"take"]}
    mods = {"Shop"=>{"class"=>true,"objects"=>["Shop"],"methods"=>methods}}
    scan = Chain::NominalArguments.new({"constants"=>["Shop"],"modules"=>mods},Set.new)
    graph = Chain::Graph.new
    id = "p:::Shop#take(x)"
    links.times { graph.add(id,:pass,source: "missing",requires: [:dispatch]) }
    graph.add(id,:gate,source: "review:shop") if review
    scan.apply([graph],tree.value,[[5,"/shop.rb",0]],nil)
    scan.facts[id]
  end

  def test_all_sites_required
    assert_equal Set["::Integer"],infer("a = 1; take(a)")
    assert_equal Set["::Integer","nil"],infer("take(1); take(nil)",links: 2)
    assert_nil infer("take(1)",links: 2)
    assert_nil infer("take(1); take(external)",links: 2)
    assert_nil infer("take(1)",review: true)
  end
end
