# frozen_string_literal: true

require "minitest/autorun"
require_relative "prefix_sites"

class PrefixSitesTest < Minitest::Test
  def test_same_text_can_be_distinct_sites
    nodes = Prism.parse("shop.item(1); shop.item(1); shop.item(2)").value.statements.body
    scan = Struct.new(:nodes) { def call_sites(req) = [nodes.fetch(req.first)] }.new(nodes)
    requests = {"slot"=>nodes.each_index.map { |i| [i,["item"]] }}
    keys = nodes.each_index.map do |i|
      Chain::PrefixSites.keys("review:" + JSON.generate(["slot",i,0]),requests,scan)
    end
    assert_equal keys[0].first,keys[1].first
    refute_equal keys[0].last,keys[1].last
    refute_equal keys[1].first,keys[2].first
  end
end
