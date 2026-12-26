# frozen_string_literal: true

# Lean holds the classes that the conformance saw to the one a fragment has.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rich_text_fragments"

class RichTextFragmentsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::RichTextFragments::SEEN.merge(changed).transform_keys(&:to_s) }
  end

  def test_lean_holds_the_classes_and_each_change_is_refused
    assert_certificate(
      "a call that gave nil" => { classes: %w[ActionText::Fragment NilClass] },
      "a run that called nothing" => { classes: [] }
    ) { |**changed| certified("rich_text_fragments", report: report(**changed), signatures: "") }
  end
end
