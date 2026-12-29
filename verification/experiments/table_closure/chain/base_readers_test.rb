# frozen_string_literal: true

require "minitest/autorun"
require_relative "base_readers"

class BaseReadersTest < Minitest::Test
  def test_erb
    assert_equal ["@item"], Chain::BaseReaders.reads("<% @x = 1 %><%# @ignored %><%= @item -%>")
    assert_nil Chain::BaseReaders.reads("<% if ready %>")
  end
end
