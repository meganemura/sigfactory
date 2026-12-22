# frozen_string_literal: true

# Lean finds a connection for each way of asking that the conformance ran.
# A run that saw another class, or a way the model has no steps for, gets
# no certificate.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "model_connections"

class ModelConnectionsCertificateTest < Minitest::Test
  include Contracts::ContractCase

  CLASSES = Contracts::ModelConnections::SEEN.fetch(:classes)

  def certify(classes) = certified("model_connections", report: { "observations" => { "classes" => classes } }, signatures: "")

  def test_lean_finds_a_connection_for_each_way_of_asking
    assert_equal [true, ""], certify(CLASSES)
  end

  def test_a_run_with_no_way_of_asking_is_refused
    assert_raises(RuntimeError) { certify({}) }
  end

  def test_another_class_or_an_unknown_way_gets_no_certificate
    assert_raises(RuntimeError) { certify(CLASSES.merge("within" => "NilClass")) }
    assert_raises(KeyError) { certify(CLASSES.merge("raw" => Contracts::ModelConnections::ADAPTER)) }
  end
end
