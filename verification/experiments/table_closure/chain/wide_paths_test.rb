# frozen_string_literal: true

require "minitest/autorun"
require_relative "wide_paths"

class WidePathsTest < Minitest::Test
  def test_only_named_owners_in_receiver_mode
    roots = Chain::WidePaths::ROOTS
    assert_equal :errors, roots[["::ActiveModel::Validations",false,"errors"]]
    assert_equal :parameters, roots[["::ActionController::StrongParameters",false,"params"]]
    assert_nil roots[["::Shop",false,"errors"]]
    assert_nil roots[["::ActionController::StrongParameters",true,"params"]]
  end
end
