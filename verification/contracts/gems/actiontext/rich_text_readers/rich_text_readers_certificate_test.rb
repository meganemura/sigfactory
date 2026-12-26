# frozen_string_literal: true

# Lean holds what the conformance read of each record to the model of the
# two methods that has_rich_text makes.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "rich_text_readers"

class RichTextReadersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ROWS = Contracts::RichTextReaders::SEEN.fetch(:rows)

  def test_lean_holds_the_readers_and_each_change_is_refused
    assert_certificate(
      "a reader that gave nil on a new record" => { "new" => %w[FalseClass NilClass] },
      "a predicate that gave the text itself" => { "written" => %w[String ActionText::RichText] }
    ) { |**changed| certified("rich_text_readers", report: { "observations" => { "rows" => ROWS.merge(changed.transform_keys(&:to_s)) } }, signatures: "") }
  end
end
