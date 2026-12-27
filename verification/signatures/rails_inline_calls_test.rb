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
    assert_equal "revision", report[:commit]
    assert_equal 0, report[:missing]
    assert_equal({sites: 8, matched: 3, ambiguous: 2, outside: 2, unresolved: 1}, report[:counts])
    assert_equal({sites: 2, untyped_result: 0, unchecked: 1}, report[:methods]["Paper#size"])
    assert_equal({sites: 1, untyped_result: 1, unchecked: 0}, report[:methods]["Paper::<<self#fold"])
    refute_match(/private_source|PrivateModel/, JSON.generate(report))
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
