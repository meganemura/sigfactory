# frozen_string_literal: true

require "minitest/autorun"
require_relative "residual_blocks"

class ResidualBlocksTest < Minitest::Test
  def test_block_shapes
    {"items.each { 1 }"=>:literal,"items.map { break 1 }"=>:control,
     "items.map(&:id)"=>:forward,"item&.name"=>:safe,
     "items.map { |x| x.price }"=>:call}.each do |text,kind|
      assert_equal kind, Chain::ResidualBlocks.classify(Prism.parse(text).value.statements.body.first)
    end
  end
end
