# frozen_string_literal: true

require "minitest/autorun"
require_relative "scope_composition"

class ScopeCompositionTest < Minitest::Test
  def parts(expr)
    tree = Prism.parse(<<~RUBY).value
      def visible
        if ready
          combined
        else
          listed
        end
      end
      def combined(shop: current)
        #{expr}
      end
    RUBY
    Chain::ScopeComposition.parts(tree.statements.body, :visible)
  end

  def test_composition
    assert_equal %i[combined listed items], parts("shop.items.or(listed).distinct")
    assert_nil parts("shop.items.or(other).distinct")
    assert_nil parts("shop.items.or(listed).first")
    assert_nil parts("shop.items.or(Other.listed).distinct")
    assert_nil parts("shop.items&.or(listed).distinct")
    assert_nil parts("return false if ready; shop.items.or(listed).distinct")
  end
end
