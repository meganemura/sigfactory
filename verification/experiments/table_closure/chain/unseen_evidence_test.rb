# frozen_string_literal: true

require "minitest/autorun"
require_relative "unseen_evidence"

class UnseenEvidenceTest < Minitest::Test
  def test_names_and_binding_are_only_a_screen
    status = lambda do |calls|
      tree = Prism.parse("class Shop; def sell(x); x; end; end; #{calls}").value
      Chain::UnseenEvidence.new.survey(tree,Set["p:::Shop#sell(x)"]).values.first
    end
    assert_equal :no_name,status.call("")
    assert_equal :no_binding,status.call("sell()")
    assert_equal :uniform,status.call("other.sell(1)")
    assert_equal :partial,status.call("sell(1); sell(value)")
    assert_equal :conflict,status.call("sell(1); sell(false)")
    assert_equal :nil_only,status.call("sell(nil)")
  end
end
