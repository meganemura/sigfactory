# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/sigfactory/core/observations"

class CoreObservationsTest < Minitest::Test
  Item = Data.define(:owner, :name, :type, :singleton)
  CART = "class Cart; def add; @count = 1; end; def price; 7; end; end"

  def test_initial_nil_is_not_discarded_and_outputs_are_untouched
    variable = Item.new("::Cart", "@count", "::Integer", false)
    method = Item.new("::Cart", "price", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect(
      [variable, variable.with(type: nil), variable.with(type: "untyped")], [method, method.with(singleton: true)], { "cart.rb" => CART }
    )
    assert_equal ["different spelling or type", "same", "singleton"], rows.map(&:reason)
    assert_equal ["nil | ::Integer", "::Integer", nil], rows.map(&:derived)
    assert_equal "::Integer", variable.type
    assert_empty rows[1].hypotheses
    assert_empty rows[1].sites
  end

  def test_an_unreadable_input_does_not_confirm_a_type
    item = Item.new("::Cart", "@count", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect([item], [], { "broken.rb" => "class Cart;" })
    assert_equal ["no query"], rows.map(&:reason)
    assert_nil rows.first.derived
  end
end
