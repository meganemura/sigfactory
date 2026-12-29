# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_blocks"

class LocalBlocksTest < Minitest::Test
  def test_named_and_captured
    node = Prism.parse("def get; x=0; each { x=1 }; x; end").value.statements.body.first
    assert_includes Chain::LocalBlocks.sources(node,node.body.body.last),:captured_write
    node = Prism.parse("def get; each { |y| y }; end").value.statements.body.first
    assert_includes Chain::LocalBlocks.sources(node,node.body.body.last.block.body.body.last),:named
  end
end
