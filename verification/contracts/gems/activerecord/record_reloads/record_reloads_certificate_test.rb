# frozen_string_literal: true

# Lean takes a run in which each call gave the record or raised, and
# refuses one that gave another value.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_reloads"

class RecordReloadsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "gave" => Contracts::RecordReloads::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_the_record_and_refuses_another_value
    assert_certificate("a reload that gave another record" => { reload: "other" }) do |**changed|
      certified("record_reloads", report: report(**changed), signatures: "")
    end
  end
end
