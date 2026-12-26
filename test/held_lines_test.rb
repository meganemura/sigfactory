# frozen_string_literal: true

# HeldLines says which lines a doubt about a value on one line reaches.

require_relative "test_helper"
require "sigfactory/held_lines"

class HeldLinesTest < Minitest::Test
  def held(text, line)
    lines = Set.new
    from = Sigfactory::HeldLines.new({ "a.rb" => Prism.parse(text).value }).hold("a.rb", line, lines)
    [lines.map(&:last).sort, from]
  end

  def test_a_def_is_held_whole
    assert_equal [[2, 3, 4], [2]], held("class A\n  def b\n    pick\n  end\n  pack\nend\n", 3)
  end

  def test_a_statement_that_shares_no_local_is_held_alone
    text = "namespace :shop do\n  task(:pack) do\n    x = 1\n    pick(x)\n  end\n  task(:send) { deliver }\nend\nsweep\n"
    assert_equal [[2, 3, 4, 5], []], held(text, 4)
    assert_equal [[6], []], held(text, 6)
    assert_equal [[8], []], held(text, 8)
  end

  def test_a_body_with_a_local_is_held_whole
    assert_equal [[1, 2, 3], []], held("rows = pick\ntask { rows }\nsweep\n", 2)
    assert_equal [[1, 2, 3, 4], []], held("each_row do |row|\n  pick\n  row.sweep\nend\nsweep\n", 2)
    assert_equal [[1, 2, 3, 4], []], held("shop {\n  pick\n  it.sweep\n}\nsweep\n", 2)
    assert_equal [[1, 2, 3], []], held("RATE = shop {\n  pick\n}\nsweep\n", 2)
    assert_equal [[1, 2, 3], []], held("shop {\n  pick }.each {\n  sweep }\nsweep\n", 2)
  end

  def test_two_statements_of_one_line_are_held_with_their_body
    assert_equal [[1, 2, 3], []], held("shop do\n  pick; sweep\nend\n", 2)
  end
end
