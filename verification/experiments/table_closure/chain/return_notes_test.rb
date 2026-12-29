# frozen_string_literal: true

require "minitest/autorun"
require_relative "return_notes"

class ReturnNotesTest < Minitest::Test
  def test_scalar_notes_exclude_unknown_alternatives
    assert_equal "bool",Chain::ReturnNotes.scalar("# @return [Boolean]")
    assert_equal "Integer",Chain::ReturnNotes.scalar("#: () -> ::Integer")
    assert_equal :unknown,Chain::ReturnNotes.scalar("# @return [Integer, nil]")
    assert_equal :unknown,Chain::ReturnNotes.scalar("# @return [Array<String>]")
  end

  def test_matching_line_does_not_cover_unannotated_overrides
    index = Chain::ReturnNotes.new
    index.read("# @return [Integer]\ndef sold; end",:gem,"shop.rb")
    mod = {"methods"=>{"sold"=>["shop.rb",2,"sold"]},"own"=>{}}
    index.eager("Shop"=>mod)
    assert_equal :all,index.coverage(["sold"])
    mod["own"]["sold"] = 0
    index.eager("Shop"=>mod)
    assert_equal :some,index.coverage(["sold"])
    assert_equal :single,index.hypothesis(["sold"])
    assert_equal :missing,index.coverage(["cost"])
  end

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
