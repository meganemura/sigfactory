# frozen_string_literal: true

require "test_helper"

# The conditions whose value the checkers type too narrowly: which defs use
# one, and which leave the value alone.
class ConditionValuesTest < Minitest::Test
  def scan(body) = Sigfactory::ConditionValues.scan("def get(x)\n#{body}\nend")

  def test_an_and_after_a_safe_call
    found = Sigfactory::ConditionValues.scan("def get(x)\n  @last = (x&.name && 1)\n  keep(1)\nend\n")
    assert_equal({ 1 => "it uses the value of an `and` after a safe call on line 2, which the checker reads in another way than Ruby" }, found.defs)
    assert_equal Set[2, 3], found.lines
    [
      "x&.name && 1", "x&.name and 1", "(x&.name) && 1", "x&.map { 1 } && 1", "begin; x&.name; end && 1", "(@y = x&.name) && 1", "(x && x&.name) && 1", "(x || x&.name) && 1", "(x&.name && 1) || 2",
      "keep(x&.name && 1)", "return x&.name && 1 if x", "[1].map { x&.name && 1 }", "case x\nwhen (x&.name && 1) then 1\nend", "x ? (x&.name && 1) : 2", "case\nwhen x then x&.name && 1\nend"
    ].each { |body| assert_equal ["it uses the value of an `and` after a safe call"], scan(body).defs.values.map { _1[/\A.*(?= on line)/] }, body }
  end

  def test_a_condition_that_only_decides
    [
      "if x&.name && 1 then 1 end", "1 unless x&.name && 1", "x&.name && 1 ? 1 : 2", "x = 1 while x&.name && 1", "x = 1 until x&.name && 1", "!(x&.name && 1)", "case\nwhen x&.name && 1 then 1\nend", "x&.name && 1\n2", "x.each { x&.name && 1 }",
      "x&.name || 1", "x && x&.name", "x.name && 1", "x&.name.nil? && 1", "x&.name"
    ].each { |body| assert_empty scan(body).defs, body }
    assert_empty Sigfactory::ConditionValues.scan("x&.name && 1\nclass A\n  x&.name && 1\nend\ndef get = x&.name && ").defs
  end

  def test_a_local_read_where_the_condition_is_false
    [
      "if (y = x&.name) then 1 else y end", "if (y = x&.name) then 1 end\ny", "(y = x&.name) || y", "1 while (y = x&.name)\ny", "unless (y = x&.name) then y end", "if !(y = x&.name) then y end", "case\nwhen (y = x&.name) then 1\nelse y\nend", "if (y = z = x&.name) then 1 else z end",
      "if (y = x&.name) then 1 end\ny ||= 1"
    ].each { |body| assert_equal ["it reads `#{body[/\bz\b/] || "y"}` where a condition with a safe call may be false"], scan(body).defs.values.map { _1[/\A.*(?= on line)/] }, body }
    ["if (y = x&.name) then y end", "if (y = x&.name) && y.size then y end", "y while (y = x&.name)", "y = x&.name\ny", "keep(y = x&.name)\ny", "unless (y = x&.name) then 1 else y end", "if (y = x.name) then 1 else y end", "if (y = x&.name)\n  1\nend"].each { |body| assert_empty scan(body).defs, body }
  end

  def test_a_condition_that_holds_two_more
    ["(x && (x || 1)) || 2", "x && (x || 1) || 2", "x || (x && (x || 1))", "(x && (y = (x || 1))) || 2"].each do |body|
      assert_equal ["it uses the value of a condition that holds two more"], scan(body).defs.values.map { _1[/\A.*(?= on line)/] }, body
    end
    ["x && (x || 1)", "x && x || 1", "x && x && x && x", "(x && x) || (x && 1)", "1 if (x && (x || 1)) || 2", "(x && !(x || 1)) || 2"].each { |body| assert_empty scan(body).defs, body }
  end
end
