# frozen_string_literal: true

require "minitest/autorun"
require_relative "review_index"

class ReviewIndexTest < Minitest::Test
  def test_roundtrip
    row = { "id" => "a" * 64, "premise" => "<script>shop()</script>", "source" => "application",
            "site" => "", "check" => "A & B", "count" => nil, "status" => "open" }
    rows = [row, row.merge("id" => "b" * 64, "count" => 1)]
    html = ReviewIndex.page("Shop", rows, [])
    refute_includes html, "<script>"
    assert_includes html, "Count unavailable"
    assert_equal rows.reverse, html.scan(%r{<pre>(.*?)</pre>}m).map { JSON.parse(CGI.unescapeHTML(_1.first)) }
    assert_raises(RuntimeError) { ReviewIndex.page("Shop", [row, row], []) }
    assert_raises(RuntimeError) { ReviewIndex.page("Shop", rows, [{ id: "c" * 64 }]) }
  end
end
