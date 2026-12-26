# frozen_string_literal: true

# Lean holds what the conformance read of each record to the model of the
# method.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rich_text_texts"

class RichTextTextsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ROWS = Contracts::RichTextTexts::SEEN.fetch(:rows)

  def test_lean_holds_the_texts_and_each_change_is_refused
    assert_certificate(
      "a record with no body that gave nil" => { "none" => %w[NilClass NilClass] },
      "a run with no record without a body" => { "none" => %w[ActionText::Content String] },
      "a text of another class" => { "body" => %w[ActionText::Content ActiveSupport::SafeBuffer] }
    ) { |**changed| certified("rich_text_texts", report: { "observations" => { "rows" => ROWS.merge(changed.transform_keys(&:to_s)) } }, signatures: "") }
  end
end
