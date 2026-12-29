# frozen_string_literal: true

require "minitest/autorun"
require_relative "waiver_evidence"

class WaiverEvidenceTest < Minitest::Test
  def test_payment_and_receiver_do_not_prove_intermediate_return
    graph = Chain::Graph.new
    graph.add("root",:return,literal: "::String",requires: [:body_identity])
    trace = Chain::ScoreProvenance.new([graph,[],Set[],Set[]],Set[])
    args = [{},Set["root"],trace]
    assert_equal :conditional, Chain::WaiverEvidence.status("root",0,*args)
    assert_equal :intermediate, Chain::WaiverEvidence.status("root",1,*args)
    assert_equal :unavailable, Chain::WaiverEvidence.status("paid",0,*args)
  end
end
