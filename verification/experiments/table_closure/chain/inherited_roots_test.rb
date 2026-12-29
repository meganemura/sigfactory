# frozen_string_literal: true

require "minitest/autorun"
require_relative "inherited_roots"

class InheritedRootsTest < Minitest::Test
  def test_inherited_source_and_intermediate_send
    scan = Chain::InheritedRoots.new
    table = {"Shop"=>{"objects"=>["Shop","Base"],"methods"=>{}},
             "Base"=>{"objects"=>["Base"],"methods"=>{"price"=>["/app/base.rb",1,"price"]}}}
    key = ["::Shop",false,"total"]
    scan.instance_variable_set(:@owners,{}.compare_by_identity)
    expressions = ["price","self.price.round","@cart.price"].map { |s| Prism.parse(s).value.statements.body.first }
    scan.instance_variable_set(:@sites,expressions.map.with_index { |expr,i| [i,[key,expr]] }.to_h)
    args = [table,Set[scan.method_id(["::Base",false,"price"])],Chain::Graph.new]
    assert_equal [:closed,true],scan.classify_root(0,*args)
    assert_equal [:closed,false],scan.classify_root(1,*args)
    assert_equal [:other],scan.classify_root(2,*args)
  end
end
