# frozen_string_literal: true

# The pipeline only checks the observation and writes nothing; another
# answer of the gem stops the run.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "public_addresses"
require_relative "../../../../pipeline/chain"

class PublicAddressesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SOURCES = { "lib/surfguard.rb" => { gem: "surfguard-0.0.0", sha256: "a" * 64 } }.freeze
  SEEN = Contracts::PublicAddresses::SEEN.transform_keys(&:to_sym)

  def test_the_pipeline_only_checks_the_observation
    text, report = written("public_addresses", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal 2, Contracts::PublicAddresses.probe(text, report.merge(written: true))
  end

  def test_another_answer_of_the_gem_stops_the_run
    assert_raises(RuntimeError) { written("public_addresses", text: BEFORE, sources: SOURCES, seen: SEEN.merge(lists: SEEN[:lists].merge("public" => ["IPAddr"]))) }
  end

  def test_the_shipped_types_hold_what_the_conformance_saw
    assert_shipped_type_holds "public_addresses", "Surfguard#resolve_public_ips", SEEN[:lists].values
    assert_shipped_type_holds "public_addresses", "Surfguard#resolve_public_ip", SEEN[:ones].values
    assert_shipped_type_holds "public_addresses", "Surfguard#resolvable_public_ip?", SEEN[:answers].values
    assert_shipped_type_holds "public_addresses", "Surfguard#blocked_address?", SEEN[:refusals].values
  end
end
