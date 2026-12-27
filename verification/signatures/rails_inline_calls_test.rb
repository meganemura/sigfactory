# frozen_string_literal: true

require "minitest/autorun"
require_relative "rails_inline_calls"

class RailsInlineCallsTest < Minitest::Test
  def inventory
    rows = %w[Paper#size Paper::<<self#fold Paper#pair Paper#pair].map { |key| {"key" => key, "visibility" => "public"} }
    rows << {"key" => "Paper#hidden", "visibility" => "private"}
    {"commit" => "revision", "rows" => rows}
  end

  def call(*declarations)
    {"method_decls" => declarations, "kind" => "typed", "return_type" => "::Integer"}
  end

  def file(calls)
    {"path" => "private_source.rb", "status" => "typed", "calls" => calls}
  end

  def test_only_unique_public_keys_count_and_application_names_stay_out
    calls = [
      call("::Paper#size", "Paper#size"),
      call("::Paper.fold").merge("return_type" => "untyped"),
      call("::Paper#size").merge("kind" => "error"),
      call("::Paper#pair"), call("::Paper#size", "::PrivateModel#size"),
      call("::Paper#hidden"), call("::PrivateModel#size"), call(),
      call("::Paper#size").merge("built" => true)
    ]
    report = RailsInlineCalls.report(inventory, [file(calls)])
    refute report.key?(:targets)
    assert_equal "revision", report[:commit]
    assert_equal 0, report[:missing]
    assert_equal({sites: 8, matched: 3, ambiguous: 2, outside: 2, unresolved: 1}, report[:counts])
    assert_equal({sites: 2, untyped_result: 0, unchecked: 1}, report[:methods]["Paper#size"])
    assert_equal({sites: 1, untyped_result: 1, unchecked: 0}, report[:methods]["Paper::<<self#fold"])
    refute_match(/private_source|PrivateModel/, JSON.generate(report))
  end

  def test_counts_sites_per_version_without_promoting_unchecked_helpers
    data = inventory
    size, fold = data["rows"]
    size["comparisons"] = {"old" => "same", "new" => "same", "other" => "changed"}
    size["local_calls"] = {"old" => [{"status" => "changed"}, {"status" => "super"}], "new" => []}
    fold["comparisons"] = {"old" => "changed", "new" => "same"}
    calls = [call("Paper#size"), call("Paper#size"), call("Paper.fold"), call("Paper#pair"), call()]
    targets = RailsInlineCalls.report(data, [file(calls)]).fetch(:targets)
    assert_equal({"same" => 2, "changed" => 1}, targets["old"][:bodies])
    assert_equal({review: 2}, targets["old"][:local_calls_on_same_body])
    assert_equal({"same" => 3}, targets["new"][:bodies])
    assert_equal({no_difference_found: 2, not_checked: 1}, targets["new"][:local_calls_on_same_body])
    assert_equal({"changed" => 2, "unreported" => 1}, targets["other"][:bodies])
    assert_empty targets["other"][:local_calls_on_same_body]
  end

  def test_constant_review_is_separate_from_calls_and_counts_sites_once
    data = inventory
    size, fold = data["rows"]
    size["comparisons"] = {"old" => "same", "new" => "same", "other" => "changed"}
    size["local_calls"] = {"old" => []}
    size["local_constants"] = {
      "old" => [{"status" => "changed"}, {"status" => "ambiguous"}],
      "new" => [{"status" => "same_syntax"}]
    }
    fold["comparisons"] = {"old" => "same", "new" => "same"}
    fold["local_constants"] = {"new" => []}
    calls = [call("Paper#size"), call("Paper#size"), call("Paper.fold")]
    targets = RailsInlineCalls.report(data, [file(calls)]).fetch(:targets)
    assert_equal({review: 2, not_checked: 1}, targets["old"][:local_constants_on_same_body])
    assert_equal({no_difference_found: 2, not_checked: 1}, targets["old"][:local_calls_on_same_body])
    assert_equal({no_difference_found: 3}, targets["new"][:local_constants_on_same_body])
    assert_empty targets["other"][:local_constants_on_same_body]
  end

  def test_untyped_results_on_matching_bodies_count_sites_once
    data = inventory
    size, fold = data["rows"]
    size["comparisons"] = {"old" => "same", "new" => "changed"}
    size["types"] = ["() ?{ () -> String } -> void", "(Integer) -> void"]
    fold["comparisons"] = {"new" => "same"}
    fold["types"] = ["() -> String", "(String) -> untyped"]
    read = call("Paper#size").merge("return_type" => "untyped")
    calls = [read, read, read.merge("kind" => "error"), call("Paper#size"),
      call("Paper.fold").merge("return_type" => "untyped")]
    targets = RailsInlineCalls.report(data, [file(calls)]).fetch(:targets)
    assert_equal({void: 2}, targets["old"][:untyped_results_on_same_body])
    assert_equal({mixed: 1}, targets["new"][:untyped_results_on_same_body])
  end

  def test_result_kind_does_not_guess_a_type_from_missing_or_invalid_input
    assert_equal :unknown, RailsInlineCalls.result_kind({})
    assert_equal :unknown, RailsInlineCalls.result_kind("types" => ["() -> String", "bad"])
    assert_equal :top, RailsInlineCalls.result_kind("types" => ["() -> top"])
    assert_equal :untyped, RailsInlineCalls.result_kind("types" => ["() -> untyped"])
    assert_equal :other, RailsInlineCalls.result_kind("types" => ["() -> Array[untyped]"])
  end

  def test_incomplete_files_and_duplicate_inputs
    missing = {"path" => "unknown.rb", "status" => "unread"}
    report = RailsInlineCalls.report(inventory, [file([]), missing, file(nil).merge("path" => "empty.rb")])
    assert_equal 3, report[:files]
    assert_equal 2, report[:missing]
    assert_empty report[:methods]
    assert_raises(ArgumentError) { RailsInlineCalls.report(inventory, [file([]), file([])]) }
  end
end
