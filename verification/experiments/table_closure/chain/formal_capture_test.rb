# frozen_string_literal: true

require "minitest/autorun"
require_relative "formal_capture"

class FormalCaptureTest < Minitest::Test
  def test_capture_is_not_a_type_for_its_siblings
    scan = Chain::EntryStores.new
    scan.scan(Prism.parse("class Shop; def total(price,*items,tax:,**options,&callback); end; end").value)
    key = ["::Shop",false,"total"]
    ids = %i[price items tax options callback].map { |name| scan.parameter_id(key,name) }
    groups = Chain::FormalCapture.partition(scan,ids.to_set)
    assert_equal Set[ids[0],ids[2]],groups[:sibling]
    assert_equal Set[ids[1]],groups[:rest_parameter_node]
    assert_equal Set[ids[3]],groups[:keyword_rest_parameter_node]
    assert_equal Set[ids[4]],groups[:block_parameter_node]
    assert_empty Chain::FormalCapture.partition(scan,Set[ids[1]])[:sibling]
  end
end
