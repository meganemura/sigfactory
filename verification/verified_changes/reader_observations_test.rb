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
    assert_equal :integer_equality, classify(:integer, "count == 0")
    assert_equal :text_equality, classify(:string, 'name == "active"')
    assert_equal :constant_lookup, classify(:string, "name == ACTIVE")
    assert_equal :unsupported, classify(:string, 'name == "#{state}"')
    assert_equal :unsupported, classify(:integer, 'count == "0"')
    assert_equal :unsupported, classify(:string, "name.present?")
    assert_equal :unsupported, classify(:boolean, "enabled.present?")
    assert_equal :unsupported, classify(:datetime, "stamp&.present?")
    assert_equal :unsupported, classify(:datetime, "stamp(1).present?")
    assert_equal :unsupported, classify(:datetime, "stamp.present?(1)")
  end

  def test_ruby_agrees_with_literal_model
    code = +"import LiteralObservation\nopen LiteralObservation\n"
    [[0, -1, 10], ["", "ok", "雪", "a\n\"b"]].each do |values|
      term = lambda do |value|
        kind = value.is_a?(Integer) ? :integer_equality : :text_equality
        node = Prism.parse(value.inspect).value.statements.body.first
        VerifiedChanges::ReaderObservations.literal_term(kind, node)
      end
      values.each do |target|
        (values + [nil]).each do |value|
          input = value.nil? ? "none" : "(some #{term.call(value)})"
          code << "example : matchesLiteral #{term.call(target)} #{input} = #{value == target} := by decide\n"
        end
      end
    end
    Constructor.verify(code, models: VerifiedChanges::ReaderContracts::MODELS + ["LiteralObservation"])
  end
end
