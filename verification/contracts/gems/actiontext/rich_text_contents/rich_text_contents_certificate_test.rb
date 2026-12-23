# frozen_string_literal: true

# Lean holds what the conformance read of each written value to the model
# of the column.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rich_text_contents"

class RichTextContentsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ROWS = Contracts::RichTextContents::SEEN.fetch(:rows)

  def test_lean_holds_the_column_and_each_change_is_refused
    assert_certificate(
      "a text that read as nil" => { "empty" => %w[NilClass NilClass] },
      "a text that read as itself before the save" => { "text" => %w[String ActionText::Content] },
      "nil that read as a content" => { "nil" => %w[NilClass ActionText::Content] }
    ) { |**changed| certified("rich_text_contents", report: { "observations" => { "rows" => ROWS.merge(changed.transform_keys(&:to_s)) } }, signatures: "") }
  end
end
