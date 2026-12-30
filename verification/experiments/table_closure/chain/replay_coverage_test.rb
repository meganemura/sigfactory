# frozen_string_literal: true

require "minitest/autorun"
require_relative "replay_coverage"
require_relative "product_baseline"

class ReplayCoverageTest < Minitest::Test
  INPUT = "p:::Shop#initialize(item)"
  FIELD = "v:::Shop@item"

  def setup
    graph = Chain::Graph.new
    graph.add(INPUT,:new,literal: "::Item",requires: [:all_calls])
    graph.add(FIELD,:write,source: INPUT)
    @model = Chain::ProductBaseline.new([graph,[INPUT,FIELD],[],[],[]],
      {INPUT=>[:untyped,nil],FIELD=>[:untyped,nil]})
  end

  def filtered(body)
    scan = Chain::ReplayCoverage.new
    scan.scan(Prism.parse("class Shop; #{body}; end").value)
    scan.restrict(@model)
  end

  def test_missed_class_construction_taints_descendants
    ["def self.buy; new(other); end","class << self; def buy; self.new(other); end; end"].each do |factory|
      model = filtered(factory)
      assert_empty model.replay([])
      assert_equal Set[[:decision,INPUT]],model.replay([INPUT]).fetch(FIELD).types
    end
    assert_equal Set["::Item"],@model.replay([]).fetch(FIELD).types
  end

  def test_other_receiver_does_not_disable_proof
    model = filtered("def self.buy; Item.new(other); end")
    assert_equal Set["::Item"],model.replay([]).fetch(FIELD).types
  end
end
