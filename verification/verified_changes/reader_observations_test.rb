# frozen_string_literal: true

require "minitest/autorun"
require_relative "reader_observations"

class ReaderObservationsTest < Minitest::Test
  def classify(kind, source)
    node = Prism.parse(source).value.statements.body.first
    VerifiedChanges::ReaderObservations.classify({ kind: kind }, node)
  end

  def test_receiver_subject_and_call_shape
    assert_equal :temporal, classify(:datetime, "stamp.present?")
    assert_equal :integral, classify(:bigint, "count.blank?")
    assert_equal :boolean_negation, classify(:boolean, "!enabled")
    assert_equal :value_comparison, classify(:integer, "count == 0")
    assert_equal :unsupported, classify(:string, "name.present?")
    assert_equal :unsupported, classify(:boolean, "enabled.present?")
    assert_equal :unsupported, classify(:datetime, "stamp&.present?")
    assert_equal :unsupported, classify(:datetime, "stamp(1).present?")
    assert_equal :unsupported, classify(:datetime, "stamp.present?(1)")
  end
end
