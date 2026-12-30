# frozen_string_literal: true

require "minitest/autorun"
require_relative "exit_slice"

class ExitSliceTest < Minitest::Test
  def analyze(body)
    tree = Prism.parse("def shop(flag, price); #{body}; end")
    assert tree.success?
    Chain::ExitSlice.analyze(tree.value.statements.body.first)
  end

  def labels(body)
    analyze(body).returns.map { |v| Prism::Node === v ? v.slice : v }.to_set
  end

  def test_fallthrough_and_kills
    assert_equal Set[:nil,"1"],labels("x=1 if flag; x")
    assert_equal Set["1","2"],labels("x=1; x=2 if flag; x")
    assert_equal Set["2"],labels("x=1; x=2; x")
    assert_equal Set["1","2",:nil],labels("case flag; when 1 then x=1; when 2 then x=2; end; x")
    assert_equal Set[Chain::ExitSlice::Param.new(:price),"1"],labels("price=1 unless flag; price")
  end

  def test_return_does_not_reach_a_later_read
    assert_equal Set["3","2"],labels("x=2; if flag; x=1; return 3; end; x")
    assert_equal Set["1","2"],labels("if flag; return 1; else; 2; end")
    assert_nil analyze("return 1,2")
  end

  def test_capture_and_reflection
    assert_equal Set[:unknown],labels("x=1; each { x=2 }; x")
    assert_nil analyze("x=1; eval('x=2'); x")
    assert_nil analyze("each { return 1 }; 2")
    assert_nil analyze("x=1; while flag; x=2; end; x")
  end

  def test_multi_assignment
    assert_equal Set["1"],labels("x,y=1,2; x")
    assert_equal Set[:nil],labels("x,y=[1]; y")
    assert_equal Set[:unknown],labels("x,y=price; y")
    assert_equal Set[:unknown],labels("x,y=[*price]; x")
  end

  def test_rescue_and_ensure
    assert_equal Set["2","3"],labels("begin; 2; rescue; 3; end")
    assert_equal Set["2",:unknown],labels("x=1; begin; x=2; rescue; x; end")
    assert_equal Set[:unknown],labels("begin; x=1; ensure; x=2; end; x")
    assert_nil analyze("begin; x=1; ensure; return 2; end")
  end
end

class CapturedSliceTest < Minitest::Test
  def read(body)
    d = Prism.parse("def sell(price); #{body}; end").value.statements.body.first
    flow = Chain::ExitSlice.analyze(d)
    node = ResponseRoute.nodes(d).grep(Prism::LocalVariableReadNode).find { |n| n.name == :price }
    flow.values.fetch(node)
  end

  def test_late_execution_and_shadowing
    initial = Set[Chain::ExitSlice::Param.new(:price)]
    assert_equal initial,read("each { sell(price) }")
    assert_equal initial,read("each { each { sell(price) } }")
    assert_equal Set[:unknown],read("each { sell(price) }; price=1")
    assert_equal Set[:unknown],read("each { |price| sell(price) }")
    assert_equal Set[:unknown],read("price=each { sell(price) }")
  end
end

class ParameterRepresentationTest < Minitest::Test
  def test_rest_element_is_not_the_array_or_keyword_hash
    ["*items","**items","&items"].each do |param|
      defn = Prism.parse("def shop(#{param}); items; end").value.statements.body.first
      assert_equal Set[:unknown],Chain::ExitSlice.analyze(defn).returns
    end
  end
end
