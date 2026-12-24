# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/confined_calls"

# ConfinedCalls says which lines may stand on the value of a call that
# nothing else reads.
class ConfinedCallsTest < Minitest::Test
  def spans(text, line: 1, name: "go", stops: Set[:raise])
    Sigfactory::ConfinedCalls.new(Prism.parse(text).value, stops).statements(line, name)&.map { [_1.from, _1.to] }
  end

  def test_a_statement_that_gives_its_value_to_no_one_holds_its_own_lines
    { "go 1\nx" => [[1, 1]], "go(\n  1\n)\nx" => [[1, 3]], "check go(1), \"\#{box.name}\", key: [2]\nx" => [[1, 1]], "go.size\nx" => [[1, 1]], "box&.go\nx" => [[1, 1]],
      "go" => [[1, 1]], "class Box; go 1; end" => [[1, 1]], "go 1 if big\nx" => [[1, 1]], "if big then 1 else go(1) end\nx" => [[1, 1]], "go(1); go(2)\nx" => [[1, 1], [1, 1]],
      "rows.each { go _1 }" => [[1, 1]], "test(\"a\") { go 1 }" => [[1, 1]], "it(\"a\") { go 1 }\nx" => [[1, 1]], "def run; go 1; nil; end" => [[1, 1]], "rows.map(&:size).go\nx" => [[1, 1]] }.each do |text, lines|
      assert_equal lines, spans(text), text
    end
    assert_equal [[1, 2]], spans("box\n  .go(1)\nx", line: 2)
  end

  def test_a_value_that_goes_on_holds_no_lines_of_its_own
    ["x = go(1)\nx", "def run = go(1)", "def run; go 1; end", "@x = check(go(1))", "check(x = go(1))\nx", "go(1) { |x| y = x }\ny", "go(1) && x.size\nx", "return go(1)", "if go(1) then x end\nx",
     "box.build { go 1 }\nx", "rows.map { go 1 }\nx", "let(:a) { go 1 }\nx", "define_method(:a) { go 1 }\nx", "case go(1)\nwhen x then y\nend\nx", "x = [go(1)]; go 2", "check(&go(1))\nx", "check(-> { go 1 })\nx",
     "raise go(1)\nx", "while go(1) do x end", "class Box < go(1); end", "x += go(1)\nx", "yield go(1)\nx"].each { assert_nil spans(_1), _1 }
    assert_nil spans("size 1", line: 1), "no call of the name"
    refute_nil spans("raise go(1)\nx", stops: Set[])
  end
end
