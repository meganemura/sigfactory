# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_containers"

class ResidualContainersTest < Minitest::Test
  def test_nested_values
    {"{x: [1, nil]}"=>[:literal,:literal,:literal],
     "[[], *items]"=>[:empty,:splat],"{x: price}"=>[:literal,:call]}.each do |text,kinds|
      assert_equal kinds, Chain::ResidualContainers.leaves(Prism.parse(text).value.statements.body.first)
    end
  end
end
