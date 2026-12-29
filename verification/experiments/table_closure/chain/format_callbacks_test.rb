# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_callbacks"

class FormatCallbacksTest < Minitest::Test
  def test_registration_shapes
    node = Prism.parse("respond_to { |f| f.html; f.json { render }; f.xml { 1 }; other(f) }").value.statements.body.first
    assert_equal %i[bare send literal dynamic],Chain::FormatCallbacks.scan(node)
  end
end
