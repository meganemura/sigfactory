# frozen_string_literal: true

require "test_helper"
require "sigfactory/ends/memo_ends"

# Which defs end with `@x ||= value`, as Results reads them.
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

  def test_two_defs_of_one_name_on_a_line_are_told_apart_by_nothing
    scan = ->(text) { Sigfactory::MemoEnds.scan(text).map(&:method) }
    assert_equal %w[one two], scan.("def one = (@x ||= 1); def two = (@y ||= 's')")
    assert_empty scan.("def self.one = @y; def one = (@x ||= 1)")
  end

  def used(body) = Sigfactory::MemoEnds.used("class Box\n  def go(c = nil)\n    #{body}\n  end\nend\n").defs.keys

  def test_a_def_that_reads_the_value_of_such_a_write
    ["(@y ||= 1).succ", "v = (@y ||= 1)", "return @y ||= 1 if c", "c ? (@y ||= 1) : 2", "if c then @y ||= 1 else 2 end", "take(@y ||= 1)", "[1].map { @y ||= 1 }",
     "($y ||= 1).succ", "(@@y ||= 1).succ", "(@y &&= 1).succ", "(c ||= 1).succ", "@y &&= 1", "x(@y ||= 1); @y ||= 2"].each do |body|
      assert_equal [2], used(body), body
    end
  end

  def test_a_write_whose_value_nothing_reads
    ["@y ||= 1", "@y ||= 1; @y", "c ||= 1; c", "@y ||= 1 if c; 2", "[1].each { @y ||= 1 }", "while c do @y ||= 1 end", "h[:a] ||= 1", "self.a ||= 1"].each do |body|
      assert_empty used(body), body
    end
  end
end
