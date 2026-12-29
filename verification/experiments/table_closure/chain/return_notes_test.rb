# frozen_string_literal: true

require "minitest/autorun"
require_relative "return_notes"

class ReturnNotesTest < Minitest::Test
  def test_only_adjacent_comment_blocks
    index = Chain::ReturnNotes.new
    index.read(<<~'CODE',:app)
      # @return [Integer]
      # number sold
      def sold; end
      # @return [Integer]

      def missed; end
      #: () -> String
      def label; end
    CODE
    assert_equal %w[label sold],index.names.keys.sort
    assert_equal 0,index.failed
  end
end
