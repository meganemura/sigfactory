# frozen_string_literal: true

require "minitest/autorun"
require_relative "truth_slice"

class TruthSliceTest < Minitest::Test
  def origins(code)
    parsed = Prism.parse("def choose(flag); #{code}; end")
    assert parsed.success?
    flow = Chain::TruthSlice.analyze(parsed.value.statements.body.first)
    flow&.returns&.map { |t| Prism::Node===t ? t.slice : t }&.to_set
  end

  def test_join
    assert_equal Set["1","2"],origins("x=flag ? 1 : nil; x || 2")
    assert_equal Set["false","3"],origins("x=flag ? false : 2; x && 3")
    assert_equal Set["1",:nil],origins("x=flag ? 1 : nil; x if x")
    assert_equal Set["fetch","3"],origins("x=fetch; x || 3")
    assert_equal Set["1","2"],origins("x=flag ? 1 : nil; unless x; 2; else; x; end")
    assert_equal Set[:unknown],origins("x=1; mutate { x=2 }; x")
  end

  def test_writer
    assert_equal Set["2",:nil],origins("x=(flag&.item=2); x")
    assert_equal Set["1","2"],origins("x=1; flag&.item=(x=2); x")
    assert_equal Set["2"],origins("x=(flag[0]=2); x")
    assert_nil origins("x=1; binding; x")
  end
end
