# frozen_string_literal: true

require "minitest/autorun"
require_relative "multiple_results"

class MultipleResultsTest < Minitest::Test
  def test_agreement_requires_all_bodies
    tag = Set["::String"]
    assert_equal :missing,Chain::MultipleResults.category([tag,:unmatched])
    assert_equal :different,Chain::MultipleResults.category([tag,Set["nil"]])
    assert_equal :same_send,Chain::MultipleResults.category([[:send,:get],[:send,:get]])
    assert_equal :literal,Chain::MultipleResults.category([tag,tag])
  end
end
