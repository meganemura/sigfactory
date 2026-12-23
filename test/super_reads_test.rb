# frozen_string_literal: true

require "test_helper"
require "sigfactory/super_reads"

# What a def that replaces a generated reader does with its super.
class SuperReadsTest < Minitest::Test
  def read(body, head = "note")
    found = Sigfactory::SuperReads.scan("class Order\n  def #{head}\n    #{body}\n  end\nend\n").first
    found && [found.line, found.method, found.guarded, found.steady]
  end

  def test_a_def_that_only_hands_super_on_is_steady
    assert_equal [2, "note", false, true], read("super")
    assert_equal [2, "note", true, true], read("super&.html_safe")
    assert_equal [2, "note", false, true], read("super().to_s.strip")
  end

  def test_anything_else_is_not
    ["super.tap { save }", "super.sub(@from, @to)", "super || build_note", "touch; super", "super.reverse!"].each do |body|
      assert_equal [2, "note", false, false], read(body), body
    end
    refute read("super", "note(at = nil)").last
    assert_equal [2, "note", true, false], read("super&.tap { it }")
  end

  def test_a_super_with_arguments_or_a_block_is_not_the_readers
    assert_nil read("super(1)")
    assert_nil read("super { 1 }")
    assert_nil read("'super'")
  end
end
