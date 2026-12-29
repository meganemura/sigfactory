# frozen_string_literal: true

require "minitest/autorun"
require_relative "derived_changes"

class DerivedChangesTest < Minitest::Test
  def reports(opaque, type = "::Integer")
    [false, true].product(%w[ivar result]).map do |conditional, rule|
      refused = opaque && !conditional
      item = { "rule" => rule, "owner" => "Cart", "name" => "price", "existing" => type,
               "derived" => refused ? nil : type, "reason" => refused ? "havoc" : "same", "sites" => [] }
      items = rule == "result" ? [item] : []
      { "conditional" => conditional, "rule" => rule, "total" => items.size, "decisions" => items,
        "hypotheses" => conditional && opaque ? ["H_line_preserves_types:cart.rb:5"] : [] }
    end
  end

  def test_same_type_with_one_fewer_premise
    delta = DerivedChanges.compare(reports(true), reports(false))
    assert_equal 1, delta[:count]
    assert_equal ["H_line_preserves_types:cart.rb:5"], delta[:gained].first[:previous_plan_premises]
    assert_empty delta[:remaining]["result"]
    assert_equal 1, DerivedChanges.compare(reports(false), reports(true))[:lost_matches].size
  end

  def test_changed_types_and_site_evidence_do_not_count
    after = reports(false)
    after[1]["decisions"].first["sites"] << "checker"
    assert_equal 0, DerivedChanges.compare(reports(true), after)[:count]
    delta = DerivedChanges.compare(reports(true), reports(false, "::String"))
    assert_equal 0, delta[:count]
    assert_equal 1, delta[:changed_or_missing].size
  end

  def test_missing_rows_and_checker_errors_are_unknown
    before = reports(true)
    assert_raises(RuntimeError) { DerivedChanges.compare(before, reports(false).drop(1)) }
    before[1]["decisions"].first["reason"] = "ArgumentError"
    assert_raises(RuntimeError) { DerivedChanges.compare(before, reports(false)) }
  end
end
