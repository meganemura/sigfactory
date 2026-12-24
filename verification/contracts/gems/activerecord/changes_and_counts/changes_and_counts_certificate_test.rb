# frozen_string_literal: true

# Lean takes the classes the conformance saw, and refuses each change that
# makes a call give another one.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "changes_and_counts"

class ChangesAndCountsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "classes" => Contracts::ChangesAndCounts::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_the_classes_and_refuses_each_change
    assert_certificate(
      "changes that are no hash" => { changes_of_a_new_record: "other" },
      "a count that is no Integer" => { count_by_sql: "plain" },
      "a hash that is a number" => { saved_changes_after_a_reload: "integer" }
    ) { |**changed| certified("changes_and_counts", report: report(**changed), signatures: "") }
  end
end
