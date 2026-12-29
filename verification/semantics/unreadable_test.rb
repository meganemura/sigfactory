# frozen_string_literal: true

require "minitest/autorun"
require_relative "unreadable"

class UnreadableTest < Minitest::Test
  def test_sites_can_share_a_line_and_a_line_can_have_two_kinds
    files = {
      "cart.rb" => "class Cart; include choice; def price; mystery; other; end; end",
      "shop.rb" => "another_call"
    }
    result = Unreadable.count(files)
    assert_equal [2, 5, 2], result.values_at(:files, :sites, :lines)
    assert_equal({ "global:unlisted_call:Prism::CallNode" => 2, "host:dynamic_call:Prism::CallNode" => 1 },
                 result[:lines_by_kind])
    assert_equal result, Unreadable.count(files.to_a.reverse.to_h)
    refute_match(/cart|choice|mystery/i, result.inspect)
  end

  def test_invalid_source_does_not_report_one_unreadable_line
    assert_raises(RuntimeError) { Unreadable.count({ "broken.rb" => "class" }) }
  end
end
