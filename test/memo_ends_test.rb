# frozen_string_literal: true

require "test_helper"
require "sigfactory/memo_ends"

# Which defs end with `@x ||= value`, as Results reads them under
# SIGFACTORY_IVAR_MEMO=1.
class MemoEndsTest < Minitest::Test
  def test_the_defs_that_end_with_a_memo
    text = <<~RUBY
      class Shelf
        def label
          prepare
          @label ||=
            name
        end

        def short = (@short ||= 1)

        def guarded
          @g ||= 1
        rescue StandardError
          nil
        end

        def first = (@a ||= 1; 2)
        def anded = (@b &&= 1)
        def local = (c ||= 1)
        def self.counted = (@count ||= 0)
      end
    RUBY
    found = Sigfactory::MemoEnds.scan(text).map { [_1.line, _1.write, _1.name] }
    assert_equal [[2, 4, "@label"], [8, 8, "@short"], [19, 19, "@count"]], found
  end
end
