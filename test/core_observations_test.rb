# frozen_string_literal: true

require "minitest/autorun"
require_relative "../lib/sigfactory/core/observations"

class CoreObservationsTest < Minitest::Test
  Item = Data.define(:owner, :name, :type, :singleton)
  CART = "class Cart; def add; @count = 1; end; def price; 7; end; end"

  def test_grouped_alias_can_reopen_the_class_it_reads
    item = Item.new("Shop::Cart", "price", "::Integer", false)
    base = "class Cart; end; module Shop; end; class Shop::Cart; def price = 7; end"
    ["Cart", "(Cart)", "((Cart))"].each do |target|
      more = "module Shop; Copy = #{target}; end; class Shop::Copy; def price = :free; end"
      [false, true].each do |lines|
        row = Sigfactory::CoreObservations.collect([], [item], { "base.rb" => base, "more.rb" => more }, line_premises: lines).fetch(0)
        assert_nil row.derived, target
      end
    end
  end

  def test_a_relative_alias_target_does_not_link_to_the_wrong_cart
    item = Item.new("Shop::Cart", "price", "::Integer", false)
    ["Shop::Cart", "Shop:: Cart"].each do |owner|
      base = "class Cart; end; module Shop; end; class #{owner}; def price = 7; end"
      child = "module Shop; Copy = Cart; end; class Basket < Shop::Copy; def price = :free; end"
      [false, true].each do |lines|
        row = Sigfactory::CoreObservations.collect([], [item], { "base.rb" => base, "more.rb" => child }, line_premises: lines).fetch(0)
        assert_nil row.derived, owner
      end
    end
  end

  def test_relative_parent_may_be_inherited_from_an_enclosing_class
    item = Item.new("Shop::Cart", "price", "::Integer", false)
    base = "class Cart; end; class Shop; end; class Shop:: Cart; def price = 7; end"
    child = "class Scope < Shop; class Basket < Cart; def price = :free; end; end"
    [false, true].each do |lines|
      row = Sigfactory::CoreObservations.collect([], [item], { "base.rb" => base, "more.rb" => child }, line_premises: lines).fetch(0)
      assert_nil row.derived
    end
  end

  def test_relative_superclass_cannot_silently_choose_an_outer_constant
    item = Item.new("Shop::Cart", "price", "::Integer", false)
    ["Shop::Cart", "Shop:: Cart", "::Shop::\nCart"].each do |owner|
      base = "class Cart; end; module Shop; end; class #{owner}; def price; 7; end; end"
      ["Cart", "Shop::Cart", "::Cart"].each do |parent|
        child = "module Shop; class Basket < #{parent}; def price; :free; end; end; end"
        [false, true].each do |lines|
          row = Sigfactory::CoreObservations.collect([], [item], { "base.rb" => base, "more.rb" => child }, line_premises: lines).fetch(0)
          if parent == "::Cart" && owner == "Shop::Cart"
            assert_equal "::Integer", row.derived
          else
            assert_nil row.derived, [owner, parent].inspect
          end
        end
      end
    end
  end

  def test_a_reopened_owner_cannot_hide_an_override_behind_whitespace
    item = Item.new("Cart", "price", "::Integer", false)
    [":: Basket", "Shop:: Basket", "Shop::\nBasket", "::Shop:: Basket", "(Shop)::Basket"].each do |path|
      child = path.include?("Shop") ? "Shop::Basket" : "Basket"
      sources = { "base.rb" => "#{CART}; module Shop; end; class #{child} < Cart; end",
                  "more.rb" => "class #{path}; def price; :free; end; end" }
      [false, true].each do |lines|
        row = Sigfactory::CoreObservations.collect([], [item], sources, line_premises: lines).fetch(0)
        assert_nil row.derived, path
        assert_equal "::Integer", row.existing
      end
    end
  end

  def test_reopening_a_module_keeps_its_nested_class_under_the_same_name
    item = Item.new("Cart", "price", "::Integer", false)
    base = "#{CART}; module Shop; class Basket < Cart; end; end"
    ["module :: Shop; class Basket", "module Other; class Shop::Basket"].each do |opening|
      sources = { "base.rb" => base, "more.rb" => "#{opening}; def price; :free; end; end; end" }
      [false, true].each do |lines|
        row = Sigfactory::CoreObservations.collect([], [item], sources, line_premises: lines).fetch(0)
        assert_nil row.derived, opening
      end
    end
  end

  def test_canonical_owners_preserve_an_unrelated_result
    item = Item.new("Cart", "price", "::Integer", false)
    ["class ::Basket", "class Shop::Basket", "module Other; class ::Shop::Basket"].each do |opening|
      source = "#{CART}; module Shop; end; #{opening}; def price; :free; end; end"
      source += "; end" if opening.start_with?("module")
      [false, true].each do |lines|
        row = Sigfactory::CoreObservations.collect([], [item], { "shop.rb" => source }, line_premises: lines).fetch(0)
        assert_equal "::Integer", row.derived, opening
        assert_empty row.hypotheses
      end
    end
  end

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
  def test_deep_expression_fails_closed_without_withdrawing_the_decision
    source = "class Cart; def price; " + ("1;" * 12_000) + "end; end"
    item = Item.new("Cart", "price", "::Integer", false)
    rows = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source })
    assert_equal 1, rows.size
    assert_equal "::Integer", rows.first.existing
    if rows.first.reason == "same"
      assert_equal "::Integer", rows.first.derived
    else
      assert_equal "SystemStackError", rows.first.reason
      assert_nil rows.first.derived
    end
  end

  def test_end_marker_only_ends_its_own_source
    item = Item.new("Cart", "price", "::Integer", false)
    other = "class Cart; def price; :free; end; end"
    ["\n", "\r\n"].each do |newline|
      source = [CART, "__END__", "not ruby ("].join(newline)
      single = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source })
      assert_equal "same", single.first.reason
      both = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source, "other.rb" => other })
      assert_nil both.first.derived
      assert_equal item.type, both.first.existing
    end
  end

  def test_unicode_parent_names_do_not_block_unrelated_results
    item = Item.new("Cart", "price", "::Integer", false)
    ["Café", "::Café", "Shop::Café"].each do |parent|
      source = "#{CART}; class Café; end; module Shop; class Café; end; end; class Basket < #{parent}; end"
      [false, true].each do |enabled|
        row = Sigfactory::CoreObservations.collect([], [item], { "cart.rb" => source }, line_premises: enabled).fetch(0)
        assert_equal "::Integer", row.derived
        assert_empty row.hypotheses
      end
    end
  end

  def test_reopening_a_subclass_does_not_hide_an_override
    item = Item.new("Cart", "price", "::Integer", false)
    ["Cart", "::Cart", "(Cart)", ":: Cart", "choose_parent", "choose_parent::Cart"].each do |parent|
      child = "class Basket < #{parent}; def price; :free; end; end"
      ["a.rb", "z.rb"].each do |position|
        sources = { "base.rb" => CART, "child.rb" => child, position => "class Basket; end" }
        row = Sigfactory::CoreObservations.collect([], [item], sources).fetch(0)
        assert_nil row.derived, sources.inspect
        assert_equal "::Integer", row.existing
      end
    end
  end
end
