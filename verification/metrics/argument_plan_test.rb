# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_plan"

class ArgumentPlanTest < Minitest::Test
  def test_nested_send
    tree = Prism.parse('x = 0; A.f("a", x.g(:b), 2)')
    ids = []
    plan = ArgumentPlan.lower(tree.value.statements.body.last, ids)
    assert_equal %i[constant_read_node string_node local_variable_read_node symbol_node send integer_node send], ids
    assert_equal "(.send (.value 0) (.cons (.value 1) (.cons (.send (.value 2) (.cons (.value 3) .empty) 4) (.cons (.value 5) .empty))) 6)", plan
  end

  def test_exclusions
    ["A&.f(1)", "A.f(*xs)", "A.f(x: 1)", "A.f { 1 }", "A.f = 1", "A.f(B&.g(1))"].each do |source|
      tree = Prism.parse(source)
      assert tree.success?
      assert_nil ArgumentPlan.lower(tree.value.statements.body.first, [])
    end
  end
end
