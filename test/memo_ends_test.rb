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
    found = Sigfactory::MemoEnds.scan(text).map { |row| [row.line, row.ends.map { [_1.line, _1.name, _1.memo] }, row.empty, row.returned] }
    assert_equal [[2, [[4, "@label", true]], false, false], [8, [[8, "@short", true]], false, false], [19, [[19, "@count", true]], false, false]], found
  end

  def ends(body)
    Sigfactory::MemoEnds.scan("class Box\n  def go(c = nil, d = nil)\n    #{body}\n  end\nend\n").map { |row| [row.ends.map { _1.memo ? _1.name : "=#{_1.name}" }, row.empty, row.returned] }.first
  end

  def test_a_memo_under_a_condition
    {
      "@y ||= 1 if c" => [%w[@y], true, false],
      "@y ||= 1 unless c" => [%w[@y], true, false],
      "(@y ||= 1) if c" => [%w[@y], true, false],
      "if c then @y ||= 1 else nil end" => [%w[@y], true, false],
      "if c then @y ||= 1 else @z ||= 2 end" => [%w[@y @z], false, false],
      "if c then @y ||= 1 elsif d then @y = 2 end" => [%w[@y =@y], true, false],
      "if c then @y ||= 1 if d else @z ||= 2 end" => [%w[@y @z], true, false],
      "return unless c; @y ||= 1" => [%w[@y], false, false],
      "return nil if d; @y ||= 1 if c" => [%w[@y], true, false],
      "return 2 unless c; @y ||= 1" => [%w[@y], false, true],
      "[1].each { return 2 }; @y ||= 1" => [%w[@y], false, true]
    }.each { |body, found| assert_equal found, ends(body), body }
  end

  def test_a_way_that_gives_another_value_leaves_the_def_out
    ["if c then @y ||= 1 else 2 end", "if c then @y ||= 1 elsif d then c end", "@y = 1 if c", "c && (@y ||= 1)", "@y ||= 1 while c", "(d; @y ||= 1) if c", "case c when 1 then @y ||= 1 end"].each do |body|
      assert_nil ends(body), body
    end
  end

  def test_two_defs_of_one_name_on_a_line_are_told_apart_by_nothing
    scan = ->(text) { Sigfactory::MemoEnds.scan(text).map(&:method) }
    assert_equal %w[one two], scan.("def one = (@x ||= 1); def two = (@y ||= 's')")
    assert_empty scan.("def self.one = @y; def one = (@x ||= 1)")
  end

  def test_a_memo_that_a_condition_may_pass_by
    text = ->(body) { "class Box\n  def self.go(c = nil)\n    #{body}\n  end\nend\n" }
    ["@x ||= 1 if c", "return unless c; @x ||= 1", "if c then @x ||= 1 else @x = 2 end"].each { |body| assert Sigfactory::MemoEnds.conditional?(text.(body)), body }
    ["@x ||= 1", "log; @x ||= 1", "@x if c", "@x ||= 1 if c; 2"].each { |body| refute Sigfactory::MemoEnds.conditional?(text.(body)), body }
  end

  # The rounds that ask which types stand on a condition read no such memo.
  def test_a_memo_that_stands_alone
    ends = ->(body) { Sigfactory::MemoEnds.alone { Sigfactory::MemoEnds.scan("class Box\n  def go(c = nil)\n    #{body}\n  end\nend\n").map { |row| [row.ends.map(&:name), row.returned] } } }
    assert_equal [[["@x"], false]], ends.("@x ||= 1")
    assert_equal [[["@x"], true]], ends.("return unless c; @x ||= 1")
    ["@x ||= 1 if c", "if c then @x ||= 1 else @x = 2 end"].each { |body| assert_empty ends.(body), body }
    assert_equal 1, Sigfactory::MemoEnds.scan("class Box\n  def go(c = nil)\n    @x ||= 1 if c\n  end\nend\n").size
  end

  def used(body) = Sigfactory::MemoEnds.used("class Box\n  def go(c = nil)\n    #{body}\n  end\nend\n").defs.keys

  def test_a_def_that_reads_the_value_of_such_a_write
    ["(@y ||= 1).succ", "v = (@y ||= 1)", "return @y ||= 1 if c", "c ? (@y ||= 1) : 2", "if c then @y ||= 1 else 2 end", "take(@y ||= 1)", "@y ||= 1 if (@y ||= 2)", "take(c ? (@y ||= 1) : (@y ||= 2))", "[1].map { @y ||= 1 }",
     "($y ||= 1).succ", "(@@y ||= 1).succ", "(@y &&= 1).succ", "(c ||= 1).succ", "@y &&= 1", "x(@y ||= 1); @y ||= 2"].each do |body|
      assert_equal [2], used(body), body
    end
  end

  def test_a_write_whose_value_nothing_reads_or_the_def_ends_with
    ["@y ||= 1", "@y ||= 1; @y", "c ||= 1; c", "@y ||= 1 if c; 2", "[1].each { @y ||= 1 }", "@y ||= 1 if c", "if c then @y ||= 1 else @z ||= 2 end", "return unless c; @y ||= 1", "while c do @y ||= 1 end", "h[:a] ||= 1", "self.a ||= 1"].each do |body|
      assert_empty used(body), body
    end
  end
end
