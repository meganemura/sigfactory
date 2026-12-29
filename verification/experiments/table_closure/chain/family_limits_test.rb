# frozen_string_literal: true

require "minitest/autorun"
require_relative "family_contracts"
require_relative "family_evidence"

class FamilyLimitsTest < Minitest::Test
  def families(other)
    scan = Chain::FamilyLimits.new
    scan.scan(Prism.parse("class Shop; def sell(x, price:); end; end; class Market; #{other}; end").value)
    modules = %w[Shop Market].to_h { |k| [k, { "objects" => [k,"Base","Object"] }] }
    scan.families(modules)
  end

  def test_shape_and_receiver_mode
    assert_equal [:other_ancestor]*2, families("def sell(y, price:); end").values
    assert_empty families("def sell(y, cost:); end")
    assert_empty families("def sell(y, price: 1); end")
    assert_empty families("def self.sell(y, price:); end")
    assert_empty families("def sell(*args); end")
  end

  def tree(body)
    Chain::FamilyShapes.tree(Prism.parse(body).value)
  end

  def test_keep_send_and_receiver_differences
    refute_equal tree("@item.sell"), tree("@cart.sell")
    refute_equal tree("@item.sell"), tree("@item.buy")
    refute_equal tree("@item.sell"), tree("@item&.sell")
    assert_equal tree("@item.sell(1)"), tree("@item.sell(2)")
  end
end
