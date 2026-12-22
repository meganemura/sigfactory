# frozen_string_literal: true

# Lean holds what each reader gave to its model of a kept value, and
# refuses another class and an object that outlived the clear.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "arel_builders"

class ArelBuildersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  ROWS = Contracts::ArelBuilders::SEEN.fetch(:rows)

  def certify(rows) = certified("arel_builders", report: { "observations" => { "rows" => rows } }, signatures: "")

  def test_lean_holds_the_readers_to_the_model
    assert_equal [true, ""], certify(ROWS)
  end

  def test_each_other_answer_is_refused
    { "arel_table" => ["Arel::Table", "Arel::Table", false], "subclass" => ["Arel::Table", "Arel::SelectManager", true],
      "arel" => ["Arel::Table", "Arel::SelectManager", true] }.each do |name, row|
      taken, printed = certify(ROWS.merge(name => row))
      refute taken, name
      assert_match Contracts::ContractCase::REFUSED, printed
    end
  end
end
