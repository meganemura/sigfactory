# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_sends"

class ResidualSendsTest < Minitest::Test
  def test_ambiguous_projected_sources
    scan = Chain::ResidualSends.new
    edge = Chain::Edge.new(:return,"root",nil,nil,[:free_result],nil)
    calls = {"target"=>[["root","first"],["root","last"]]}
    assert_nil scan.terminal(edge,"target",calls)
  end
end
