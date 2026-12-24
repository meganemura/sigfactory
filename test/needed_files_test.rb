# frozen_string_literal: true

require_relative "test_helper"

class NeededFilesTest < Minitest::Test
  FILES = {
    "cart.rbs" => "class ::Cart\n  def initialize: (::Fake::Clock clock) -> void\nend\n",
    "fake.rbs" => "module ::Fake\nend\n",
    "fake/clock.rbs" => "class ::Fake::Clock < ::Fakes\nend\n",
    "fakes.rbs" => "class ::Fakes\nend\n",
    "cart_test.rbs" => "class ::CartTest < ::Suite\n  @cart: ::Cart\nend\n",
    "suite.rbs" => "class ::Suite\nend\n"
  }.freeze
  BESIDE = { "Fake" => "fake.rbs", "Fake::Clock" => "fake/clock.rbs", "Fakes" => "fakes.rbs", "CartTest" => "cart_test.rbs", "Suite" => "suite.rbs" }.freeze

  # What a kept signature names stays, with the modules around it and what it
  # stands on in turn. A test class that nothing names goes, and so does what
  # it alone stands on.
  def test_a_file_stays_where_a_kept_one_names_it
    assert_equal %w[cart.rbs fake.rbs fake/clock.rbs fakes.rbs], Sigfactory::NeededFiles.of(FILES, BESIDE).keys
    assert_equal FILES, Sigfactory::NeededFiles.of(FILES, {})
    assert_equal FILES.keys, Sigfactory::NeededFiles.of(FILES, BESIDE.except("CartTest")).keys
  end

  # So does what a note of the check names.
  def test_a_file_stays_where_a_note_names_it
    assert_equal FILES.keys, Sigfactory::NeededFiles.of(FILES, BESIDE, ["::CartTest & ::Held | ::Cart & ::Held"]).keys
  end

  # A name that no file declares is passed over.
  def test_a_name_with_no_file_changes_nothing
    assert_equal ["a.rbs"], Sigfactory::NeededFiles.of({ "a.rbs" => "class ::A < ::B\nend\n" }, { "B" => "b.rbs" }).keys
  end
end
