# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_fields"

class PaidFieldsTest < Minitest::Test
  def test_paid_input_still_requires_initialization_at_read
    g = Chain::Graph.new
    g.add("v:x",:write,literal: "nil")
    g.add("v:y",:write,source: "v:x",requires: [:after_initialization])
    g.add("result",:read,source: "v:y",requires: [:after_initialization])
    model = Chain::Minimum.new(g)
    assert_equal ["v:y"], Chain::PaidFields.dependencies(model,g,Set["v:y"],"result")
    assert_equal ["v:y","v:x"], Chain::PaidFields.dependencies(model,g,Set.new,"result")
  end
end
