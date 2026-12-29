# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_calls"

class SharedCallsTest < Minitest::Test
  def test_separate_equal_text
    sites = Prism.parse("a.foo; a.foo").value.statements.body
    requests = 3.times.map { [nil,"foo",nil,nil,0,["foo"]] }
    scan = Object.new
    scan.define_singleton_method(:call_sites) { |r| [sites[r.equal?(requests.last) ? 1 : 0]] }
    graph = Chain::Graph.new
    fees = Set.new
    demands = {}
    requests.each_with_index do |r,i|
      id = "m:#{i}"
      demands[id] = [r]
      fee = Chain::PathPrice.keys(id,0,r,false).first
      fees << fee
      graph.add(id,:gate,source:fee)
    end
    rows = Chain::SharedCalls.groups([nil]*5+[demands],[graph,demands.keys,nil,fees],scan)
    assert_equal [2,1],rows.map(&:size)
  end
end
