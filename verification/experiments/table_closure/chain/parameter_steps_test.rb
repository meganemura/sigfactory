# frozen_string_literal: true

require "minitest/autorun"
require_relative "parameter_steps"

class ParameterStepsTest < Minitest::Test
  def indexed?(name,owner = "ActionController::Parameters")
    entry = ["/gems/actionpack/lib/action_controller/metal/strong_parameters.rb",1,name]
    modules = { "ActionController::Parameters" => { "objects" => [owner] } }
    (modules[owner] ||= {})["methods"] = { "require" => entry }
    Chain::ParameterSteps.indexed?(modules,"require")
  end

  def test_original_method_in_expected_owner
    assert indexed?("require")
    refute indexed?("fetch")
    refute indexed?("require","Shop")
  end
end
