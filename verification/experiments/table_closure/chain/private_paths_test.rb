# frozen_string_literal: true

require "minitest/autorun"
require_relative "private_paths"

class PrivatePathsTest < Minitest::Test
  def test_receiver_availability_is_separate_from_contract_status
    classify = ->(root) { Chain::PrivatePaths.origin(root,Set["x","y"],Set["a"],Set["a","b","x"]) }
    assert_equal :unmapped, classify.call(nil)
    assert_equal :base, classify.call("a")
    assert_equal [:slot,:paid], classify.call("b")
    assert_equal [:slot,:open], classify.call("c")
    assert_equal [:contract,:paid], classify.call("x")
    assert_equal [:contract,:open], classify.call("y")
  end
end
