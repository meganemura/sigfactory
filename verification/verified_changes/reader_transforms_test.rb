# frozen_string_literal: true

require "minitest/autorun"
require_relative "reader_transforms"

class ReaderTransformsTest < Minitest::Test
  Probe = VerifiedChanges::ReaderTransforms

  def rewrite(body, kind = :integer)
    src = Probe.new("class Sample; def f; #{body}; end; end")
    field, node = src.expression(:f)
    Probe.rewrite(node, { kind: kind }) if field
  end

  def test_polarity_and_type_boundary
    assert_equal "!count.nil?", rewrite("count.present?")
    assert_equal "self.count.nil?", rewrite("return self.count.blank?", :datetime)
    %i[boolean string text array].each { |kind| assert_nil rewrite("count.blank?", kind) }
    %w[count&.blank? count.blank?(1) count(1).present? count.to_s.present? count.presence].each do |body|
      assert_nil rewrite(body)
    end
    assert_nil rewrite("log; count.blank?")
    assert_nil rewrite("count.blank?; end; def count; false")
  end

  def test_specializations
    cases = %i[bigint integer datetime].product([true, false], %i[blank? present?])
    assert_equal 12, Probe.verify(cases.map { |kind, required, op| [{ kind:, required: }, op] })
  end
end
