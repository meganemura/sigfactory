# frozen_string_literal: true

require "minitest/autorun"
require_relative "paired_evidence"

class PairedEvidenceTest < Minitest::Test
  def test_receiver_contract_is_not_result_contract
    fee = "review:" + JSON.generate(["slot",0,0])
    tokens = Set[fee,"contract"]
    audit = ->(root,path) do
      Chain::PairedEvidence.classify(tokens.map { |t| [t,:outside] },Set[fee],Set["contract"],
                                     {"slot"=>[[root,path]]})
    end
    assert_equal :pair,audit.call("contract",["size"])
    assert_equal :chain,audit.call("contract",%w[items size])
    assert_equal :indirect,audit.call("local",["size"])
    tokens << "review:memo:field"
    assert_equal :memo,Chain::PairedEvidence.classify(tokens.map { |t| [t,:outside] },tokens-["contract"],Set["contract"],{})
  end
end
