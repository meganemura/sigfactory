# frozen_string_literal: true

require "minitest/autorun"
require_relative "shared_reader"

class SharedReaderTest < Minitest::Test
  Probe = VerifiedChanges::SharedReader
  SRC = "class Item; def ready; return false if title.blank?; true; end; end"
  EDIT = "class Item; def ready = title.present?; end"

  def test_checked_template
    assert_equal :conditional, Probe.check(SRC, EDIT, :ready, :title)[:status]
    assert_equal [false, true], Probe.check(SRC, EDIT.sub("present?", "blank?"), :ready, :title)[:blank]
  end

  def test_different_reader_or_override_stops_projection
    [EDIT.sub("title", "other"), EDIT.sub("Item;", "Item; def title = nil;"),
     EDIT.sub("ready", "ready(x)"), EDIT.sub("title.", "title&."),
     EDIT.sub("title.", "title.strip.")].each do |src|
      assert_equal :unknown, Probe.check(SRC, src, :ready, :title)[:status]
    end
  end
end
