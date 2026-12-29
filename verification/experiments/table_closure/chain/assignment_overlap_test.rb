# frozen_string_literal: true

require "minitest/autorun"
require_relative "assignment_overlap"

class AssignmentOverlapTest < Minitest::Test
  def overlap(body)
    scan = Chain::AssignmentOverlap.new
    scan.scan(Prism.parse("class Shop; def sell(x); #{body}; end; def buy(y); end; end").value)
    key = scan.defs.keys.first
    ids = [scan.method_id(key), scan.field(key,:@item), scan.parameter_id(key,:x),
           scan.parameter_id(scan.defs.keys.last,:y)]
    scan.overlaps(ids.to_set).map { |set| set.map { _1[0] }.sort }
  end

  def test_occurrence_is_not_text
    assert_equal [%w[m p v]], overlap("@item = x")
    assert_equal [%w[p v]], overlap("buy(@item = price)")
    assert_empty overlap("@item = price; price")
    assert_empty overlap("@item = x.price; nil")
  end
end
