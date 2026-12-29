# frozen_string_literal: true

require "minitest/autorun"
require_relative "expression_flow"

class ExpressionFlowTest < Minitest::Test
  def classes(expr)
    Chain::ExpressionFlow.new.classes(Prism.parse(expr).value.statements.body.last)
  end

  def test_every_branch_and_unknown
    assert_equal Set["String","Array"],classes("(flag ? 'x' : [])")
    assert_equal Set["Hash","NilClass"],classes("if flag; {}; end")
    assert_equal Set["Array",:unknown],classes("external || []")
    assert_equal Set["Integer","String",:unknown],classes("case key; when 1; 1; when 2; 'a'; else; eval(code); end")
    assert_equal Set[:unknown], classes("x = params[:id]")
  end
end
