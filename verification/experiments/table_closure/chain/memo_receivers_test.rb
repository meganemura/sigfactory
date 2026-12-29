# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_receivers"

class MemoReceiversTest < Minitest::Test
  def test_other_store
    tree = Prism.parse("def data; @data ||= parse; end; def clear; @data = nil; end").value
    assert_equal [:parse,2], Chain::MemoReceivers.classify_body(tree.statements.body.first.body,tree)
  end
end
