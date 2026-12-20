# frozen_string_literal: true

# Lean holds what the conformance saw to the model of deliver_later:
# each argument came back as the class the model gives it. Another
# class is refused.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "delivered_arguments"

class DeliveredArgumentsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(classes = Contracts::DeliveredArguments::SEEN) = { "observations" => { "classes" => classes } }

  def test_lean_holds_the_classes_to_the_model_and_another_class_is_refused
    other = Contracts::DeliveredArguments::SEEN.merge("Symbol" => "String")
    assert_certificate("a Symbol that came back as a String" => [other]) do |*classes|
      certified("delivered_arguments", report: report(*classes), signatures: "")
    end
  end

  def test_no_observation_stops_the_writer
    assert_raises(KeyError) { certified("delivered_arguments", report: { "observations" => {} }, signatures: "") }
  end
end
