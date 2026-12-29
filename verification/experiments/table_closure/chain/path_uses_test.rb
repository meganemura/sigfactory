# frozen_string_literal: true

require "minitest/autorun"
require_relative "path_uses"

class PathUsesTest < Minitest::Test
  def category(source)
    tree = Prism.parse("def shop(x); #{source}; end")
    assert tree.success?
    Chain::PathUses.new.classify(tree.value.statements.body.first.body, :x)
  end

  def test_paths
    assert_equal :always_multi, category("x.a; x.b")
    assert_equal :sometimes_multi, category("x.a && x.b")
    assert_equal :separate, category("return x.a if flag; x.b")
    assert_equal :separate, category("case flag; when 1; x.a; else x.b; end")
    assert_equal :unsupported, category("while flag; x.a; x.b; end")
  end

  def test_alternatives
    demand = Object.new
    def demand.mask(name) = name == "a" ? 3 : 6
    result = Chain::PathUses.filter([Set[[:a, 0]], Set[[:b, 0]]], 7, demand)
    assert result[:overfiltered]
    refute result[:reduced]
  end
end
