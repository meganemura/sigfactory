# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_withdrawal"

class GuardWithdrawalTest < Minitest::Test
  def test_join_loses_support_even_when_other_guard_survives
    graph = Chain::Graph.new
    {"a"=>"nil","b"=>"::String"}.each do |key,type|
      graph.add(key,:return,literal:type)
      graph.add(key,:return,stop: :outside)
      graph.add("join",:pass,source:key)
    end
    table = Chain::GuardTable.new([graph,graph.rows.keys,[],[],[]]).solve
    assert_equal [["a"],["b"],Set["a","join"],Set["b"]],Chain::GuardWithdrawal.partition(table)
  end
end
