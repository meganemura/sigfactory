# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require_relative "top"

class TopTest < Minitest::Test
  def stream(rows)
    StringIO.new(rows.map { JSON.generate(_1) + "\n" }.join)
  end

  def test_same_subject_counts_once_and_distinct_sites_stay_separate
    row = { subject: "item", at: "desk.rb:1", kind: "argument", what: "missing" }
    rows = [row, row, row.merge(at: "desk.rb:2"), row.merge(subject: "price"), row.merge(kind: "unread")]
    result = Top.rank(stream(rows))
    assert_equal [2, 1, 1], result.map { _1[:count] }
    assert_equal [[1, 2, 4], [3], [5]], result.map { _1[:lines] }
    assert_equal "unknown", result.last[:status]
    assert_equal 2, Top.rank(stream([row.merge(at: nil), row.merge(at: nil, subject: "price")])).size
  end

  def test_reviewed_and_unmeasured
    root = { site: "", premise: "example", count: 4, status: "open" }
    rows = [root.merge(count: nil), root.merge(status: "reviewed"), root, root, root.merge(count: 10), root, root, root]
    out = StringIO.new
    err = StringIO.new
    Top.show(stream(rows), out, err)
    assert_equal [5, 3, 4, 6, 7], out.string.lines.flat_map { JSON.parse(_1).fetch("lines") }
    assert_includes err.string, "8 input rows, 5 shown of 8 groups, 1 with unknown count, 1 reviewed"
    assert_nil Top.rank(stream(rows)).last[:count]
    assert_empty Top.rank(stream([]))
    assert_raises(JSON::ParserError) { Top.rank(StringIO.new("{")) }
    assert_raises(ArgumentError) { Top.rank(stream([root, { what: "missing" }])) }
  end
end
