# frozen_string_literal: true

# Lean holds what each call gave to its model of the finders. Each change
# below makes a call give another value, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "password_finders"

class PasswordFindersCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::PasswordFinders::SEEN

  def certify(classes: CLASSES)
    certified("password_finders", report: { "observations" => { "classes" => classes } }, signatures: "")
  end

  def test_lean_holds_each_call_and_each_change_is_refused
    assert_certificate(
      "a wrong password that gave the record" => { classes: CLASSES.merge("wrong" => "record") },
      "a right password that gave nil" => { classes: CLASSES.merge("right" => "nil") },
      "a relation without the row that gave a record" => { classes: CLASSES.merge("scoped_out" => "record") }
    ) { |**changed| certify(**changed) }
  end
end
