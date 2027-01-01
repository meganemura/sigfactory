# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "cable_servers"

class CableServersTest < Minitest::Test
  include Contracts::ContractCase

  def test_only_the_module_function
    assert_equal [["ActionCable::<<self#server", "() -> ::ActionCable::Server::Base", "@server", ["ActionCable::Server::Base"], "cable_servers"]],
      Contracts::CableServers.gives.map { _1.values_at(:method, :type, :keeps, :makes, :expands) }
  end

  def test_certificate
    assert_certificate("other class" => [%w[other same]], "not cached" => [%w[server different]], "missing" => [[]]) do |rows = Contracts::CableServers::SEEN|
      certified("cable_servers", report: { "observations" => { "results" => rows } }, signatures: "")
    end
  end
end
