# frozen_string_literal: true

require "minitest/autorun"
require_relative "direct_reader"

class DirectReaderTest < Minitest::Test
  Reader = VerifiedChanges::DirectReader
  SOURCE = "class Item; def label; title; end; end"
  COLUMN = { kind: :string, required: false }.freeze

  def test_explicit_return_preserves_loaded_value
    edited = SOURCE.sub("title", "return self.title")
    result = Reader.check(SOURCE, edited, :label, COLUMN)
    assert_equal :conditional, result[:status]
    assert_equal :title, result[:field]
    assert result[:review]
  end

  def test_different_projection_is_not_a_direct_return
    ["other", "title.presence", "title || false", "title(1)", "log; title",
     "title; end; def title; nil", "self&.title", "return title, title"].each do |expr|
      assert_equal :unknown, Reader.check(SOURCE, SOURCE.sub("title", expr), :label, COLUMN)[:status]
    end
    refute Reader.new(SOURCE.sub("title", "log; title")).reads?(:label, :title)
    assert_equal :unknown, Reader.check(SOURCE, SOURCE, :label, COLUMN.merge(kind: :integer))[:status]
  end
end
