# frozen_string_literal: true

# What the contract gives the gem: a method that never returns. It puts
# nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rejected_connections"

class RejectedConnectionsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_a_method_that_never_returns
    assert_equal [["ActionCable::Connection::Authorization#reject_unauthorized_connection", "() -> bot"]], Contracts::RejectedConnections.gives.map { _1.values_at(:method, :type) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("rejected_connections", text: "class ::Parcel\nend\n", sources: {}, seen: { ends: Contracts::RejectedConnections::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
