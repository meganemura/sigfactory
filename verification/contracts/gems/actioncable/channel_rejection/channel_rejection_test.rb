# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "channel_rejection"

class ChannelRejectionTest < Minitest::Test
  include Contracts::ContractCase

  def test_private_channel_method
    assert_equal [["ActionCable::Channel::Base#reject", "() ?{ (untyped) -> untyped } -> true"]],
      Contracts::ChannelRejection.gives.map { _1.values_at(:method, :type) }
  end

  def test_no_pipeline_signature
    text, report = written("channel_rejection", sources: {}, seen: { results: Contracts::ChannelRejection::SEEN })
    assert_empty text
    refute report.key?(:unresolved)
  end

  def test_certificate
    assert_certificate("changed return" => { results: %w[true true other] },
                       "missing call" => { results: %w[true true] }) do |results: Contracts::ChannelRejection::SEEN|
      certified("channel_rejection", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end
end
