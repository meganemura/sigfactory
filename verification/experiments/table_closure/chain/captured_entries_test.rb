# frozen_string_literal: true

require "minitest/autorun"
require_relative "captured_entries"

class CapturedEntriesTest < Minitest::Test
  def trial(expr,late:Set.new)
    parsed = Prism.parse("class Shop\n def buy(x); end\n def run; #{expr}; end\nend")
    assert parsed.success?
    mods = {"Shop"=>{"class"=>true,"objects"=>%w[Shop Kernel],"methods"=>{"buy"=>["/runbox/app/shop.rb",2,"buy"]}},
      "Kernel"=>{"methods"=>{"method"=>0}},"Method"=>{"objects"=>["Method"],"methods"=>{"call"=>0,"to_proc"=>0}},
      "Array"=>{"objects"=>["Array"],"methods"=>{"each"=>0,"map"=>0}}}
    scan = Chain::CapturedEntries.new({"modules"=>mods,"constants"=>mods.keys},late)
    scan.setup(parsed.value,[[4,"/shop.rb",0]],nil)
    graph = Chain::Graph.new
    id="p:::Shop#buy(x)"
    graph.add(id,:outside,stop: :no_visible_call)
    scan.cohort=Set[id]
    model = scan.apply(Chain::ProductBaseline.new([graph,[id],[],[],[]],{id=>[:untyped,nil]}))
    fees = model.prices.select { |_,kind| kind==:review }.keys
    fees.each { |f| assert_nil model.replay(fees-[f])[id] }
    model.replay(fees)[id]&.types
  end

  def test_calls
    assert_equal Set["::Integer","::String"],trial("h = method(:buy); h.call(1); h.call('x')")
    assert_equal Set["::Integer","::String"],trial("[1,'x'].map(&method(:buy))")
    assert_nil trial("h = method(:buy); h = other if flag; h.call(1)")
    assert_nil trial("h = method(:buy)")
    assert_nil trial("h = method(:buy); register(h); h.call(1)")
    assert_nil trial("[1].each(&method(:buy))",late:Set[["Method","to_proc"]])
    assert_nil trial("[1,other].map(&method(:buy))")
  end
end
