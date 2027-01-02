# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/rescued_blocks"

class RescuedBlocksTest < Minitest::Test
  YIELD_LIB = <<~RUBY
    class Row
      class Undo < StandardError
      end
      def self.together
        yield
      rescue Undo
        nil
      end
    end
  RUBY

  FORWARD_LIB = <<~RUBY
    class Row
      Undo = Class.new(StandardError)
      class << self
        def together(&work)
          guard(work)
        end
        private
        def guard(work)
          result = nil
          begin
            result = work.call
          rescue Undo
            result = nil
          end
          result
        end
      end
    end
  RUBY

  def test_extracts_rescued_block_methods
    found = Sigfactory::RescuedBlocks.blocks("library.rb" => YIELD_LIB)
    assert_equal 1, found.size
    assert_equal "Row", found.first.owner
    assert_equal "together", found.first.name
    assert_equal true, found.first.singleton
    assert_equal "Undo", found.first.error

    found2 = Sigfactory::RescuedBlocks.blocks("library.rb" => FORWARD_LIB)
    assert_equal 1, found2.size
    assert_equal "Row", found2.first.owner
    assert_equal "together", found2.first.name
    assert_equal true, found2.first.singleton
    assert_equal "Undo", found2.first.error
  end

  def test_rejects_error_raised_or_early_exit
    blocks = Sigfactory::RescuedBlocks.blocks("library.rb" => YIELD_LIB)
    assert_equal blocks, Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "class Till < Row\n  def self.open = together { first || make }\nend\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "raise Undo\ntogether { 1 }\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "together { next if x; 1 }\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "together { break if x; 1 }\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "together(&blk)\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "Object.const_get(:Undo)\ntogether { 1 }\n" }, blocks)
  end

  def test_rejects_library_raising_error
    raising = YIELD_LIB + "\nRow.instance_eval { raise Undo }\n"
    assert_equal [], Sigfactory::RescuedBlocks.blocks("library.rb" => raising)

    aliased = YIELD_LIB + "\nE = Undo\nraise E\n"
    assert_equal [], Sigfactory::RescuedBlocks.blocks("library.rb" => aliased)

    cond_singleton = <<~RUBY
      class Row
        class Undo < StandardError
        end
        class << self
          def together
            yield
          rescue Undo
            nil
          end
          if true
            def together
              nil
            end
          end
        end
      end
    RUBY
    assert_equal [], Sigfactory::RescuedBlocks.blocks("library.rb" => cond_singleton)

    helper_redef = FORWARD_LIB + "\nclass Row\n  def self.guard(work) = nil\nend\n"
    assert_equal [], Sigfactory::RescuedBlocks.blocks("library.rb" => helper_redef)
  end

  def test_rejects_app_helper_redef_and_dynamic_error
    blocks = Sigfactory::RescuedBlocks.blocks("library.rb" => FORWARD_LIB)
    assert_equal "guard", blocks.first.helper
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "class Till < Row\n  def self.guard(w) = nil\nend\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "('Un' + 'do').constantize\n" }, blocks)
    assert_equal [], Sigfactory::RescuedBlocks.safe_blocks({ "a.rb" => "class Till < Row\n  prepend Other\nend\n" }, blocks)
  end
end
