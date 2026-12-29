# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_receivers"

class PaidReceiversTest < Minitest::Test
  def test_consistent_paid_type
    table = {"constants"=>%w[Shop Market],"modules"=>%w[Shop Market].to_h { |name|
      [name,{"class"=>true,"objects"=>[name],"methods"=>{"cost"=>0,name.downcase=>0}}]
    }}
    graph = Chain::Graph.new
    graph.add("copy",:pass,source: "paid")
    graph.add("bad",:pass,source: "paid",requires: [:free_result])
    graph.add("mixed",:return,source: "paid")
    graph.add("mixed",:return,literal: "nil")
    paid = Set["paid"]
    requests = {}
    %w[cost shop].each do |name|
      request = ["copy",name,nil,nil,0,[name]]
      fee = Chain::PathPrice.keys(name,0,request,false).first
      graph.add(name,:gate,source: fee)
      paid << fee
      requests[name] = [request]
    end
    scan = Chain::PaidReceivers.new(table,Set.new)
    assert_equal %w[copy paid],scan.origins(graph,paid).keys.sort
    groups = scan.groups(graph,paid,requests)
    assert_equal 2,groups.fetch("paid").size
    assert_equal Set["Shop"],scan.scenarios(groups).fetch("paid")
    assert_nil scan.destinations(%w[shop market],"Shop")
    late = Chain::PaidReceivers.new(table,Set[["Shop","cost"]])
    assert_empty late.scenarios(groups).fetch("paid")
  end
end
