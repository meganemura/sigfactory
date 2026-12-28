# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/sigfactory/core/observations"

class LinePlanBuilderTest < Minitest::Test
  Item = Data.define(:owner, :name, :type, :singleton)

  def compare(texts, enabled: false)
    method = Item.new("Cart", "price", "::Integer", false)
    Sigfactory::CoreObservations.collect([], [method], texts, line_premises: enabled).fetch(0)
  end

  def test_only_the_requested_comparison_uses_line_premises
    files = {
      "shop.rb" => "class Cart; def price; 7; end; end\nunknown_call",
      "cart.rb" => "unknown_call; other_call\r\n__END__\r\nignored"
    }
    before = compare(files)
    assert_nil before.derived
    assert_empty before.hypotheses
    conditional = compare(files, enabled: true)
    assert_equal "::Integer", conditional.derived
    assert_equal %w[H_line_preserves_types:cart.rb:1 H_line_preserves_types:shop.rb:2], conditional.hypotheses.sort
    assert_equal before, compare(files)
  end

  def test_a_parse_error_and_an_unknown_parent_stay_unconfirmed
    ["def", "class Basket < choose_parent; end"].each do |source|
      row = compare({ "cart.rb" => "class Cart; def price; 7; end; end", "other.rb" => source }, enabled: true)
      assert_nil row.derived
      assert_empty row.hypotheses
    end
  end

  def test_a_premise_does_not_supply_a_result_type
    row = compare({ "cart.rb" => "class Cart; def price; unknown_call; end; end" }, enabled: true)
    assert_nil row.derived
    assert_equal ["H_line_preserves_types:cart.rb:1"], row.hypotheses
  end
end
