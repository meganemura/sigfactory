# frozen_string_literal: true

# Lean takes how each call of the conformance ended, and refuses each change.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "filenames"

class FilenamesCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => { "classes" => Contracts::Filenames::SEEN.merge(changed.transform_keys(&:to_s)) } }
  end

  def test_lean_takes_the_ends_and_refuses_each_change
    assert_certificate(
      "a blob whose name is a text" => { filename: "text" },
      "a text that is no String" => { to_s: "other" },
      "no name that gives a text" => { to_s_of_no_name: "text" }
    ) { |**changed| certified("filenames", report: report(**changed), signatures: "") }
  end
end
