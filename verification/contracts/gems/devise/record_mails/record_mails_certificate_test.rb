# frozen_string_literal: true

# Lean holds what the conformance saw to the model: Devise gives the class
# its setting names, and no method of Ruby that takes a name, a text, a
# path, or a module takes a record.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "record_mails"

class RecordMailsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::RecordMails::SEEN

  def report(setting: true, **refused)
    { "observations" => { "setting" => setting, "refused" => SEEN.fetch("refused").merge(refused.transform_keys(&:to_s)) } }
  end

  def test_lean_holds_what_was_seen_and_each_change_is_refused
    assert_certificate(
      "another class than the setting's" => { setting: false },
      "a define_method that took the record" => { define_method: false }
    ) { |**changed| certified("record_mails", report: report(**changed), signatures: "") }
  end

  def test_a_method_the_conformance_did_not_call_stops_the_writer
    seen = report
    seen.fetch("observations").fetch("refused").delete("class_eval")
    assert_raises(KeyError) { certified("record_mails", report: seen, signatures: "") }
  end
end
