# frozen_string_literal: true

require "minitest/autorun"
require_relative "check_safe_navigation"

class CheckSafeNavigationTest < Minitest::Test
  ROOT = File.join(__dir__, "codetriage")

  def setup
    skip "CodeTriage submodule unavailable" unless File.file?(File.join(ROOT, CheckNilAssociation::FILE))
    @data = JSON.load_file(File.join(__dir__, "../../docs/research/2026-12/20-change.json"))
  end

  def test_change
    report = CheckSafeNavigation.verify(ROOT, @data)
    assert_equal ["cold"], report[:changed]
    assert_equal %w[assigned nil_name reader_error name_error], report[:preserved]
  end

  def test_rejects_a_different_edit
    @data["edited"].sub!("&.name", ".try(:name)")
    assert_raises(RuntimeError) { CheckSafeNavigation.verify(ROOT, @data) }
  end

  def test_lean_rejects_missing_effect_or_swallowed_exception_or_false_equivalence
    [->(r) { r["name_error"]["events"].delete("effect") },
     ->(r) { r["reader_error"]["outcome"] = { "returned" => nil } },
     ->(r) { r["cold"] = @data["before"]["cold"] }].each do |edit|
      data = JSON.parse(JSON.generate(@data))
      edit.call(data["after"])
      error = assert_raises(RuntimeError) { CheckSafeNavigation.verify(ROOT, data) }
      assert_includes error.message, "Change.lean"
    end
  end
end
