# frozen_string_literal: true

require "minitest/autorun"
require_relative "generators"

class GeneratorsTest < Minitest::Test
  G = Chain::Generators

  def test_shared_body
    body = "last = xs.last; xs.pop.to_h; helper.call(xs)"
    regular = "mod.define_method(name) do |*xs| #{body} end"
    wrapped = "mod.define_method(name, wrap { |*xs| #{body} })"
    assert_equal :options, G.shape(regular, 1).first
    assert_equal G.shape(regular, 1), G.shape(wrapped, 1)
    assert_equal :scope, G.shape("proc { |*xs| all._exec_scope(*xs) }", 1).first
    assert_equal :delegate, G.shape("delegate :sale, to: :all", 1).first
    assert_equal :unknown, G.shape("proc { |x| x }", 1).first
  end

  def test_roles
    ["buy(@item)", "buy(@item, 1)", "buy(item: @item)", "buy(@item, *tail)"].zip(
      [:last, :earlier, :keyword, :dynamic]
    ).each do |code, expected|
      call = Prism.parse(code).value.statements.body.first
      field = ResponseRoute.nodes(call).grep(Prism::InstanceVariableReadNode).first
      assert_equal expected, G.position(call, field)
    end
  end
end
