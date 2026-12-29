# frozen_string_literal: true

require "minitest/autorun"
require_relative "model_parameters"

class ModelParametersTest < Minitest::Test
  def test_last_component_and_acronym
    assert_equal "line_item",Chain::ModelParameters.key("Shop::LineItem")
    assert_equal "api_key",Chain::ModelParameters.key("APIKey")
  end
end
