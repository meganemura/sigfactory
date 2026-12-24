# frozen_string_literal: true

# What the form attributes contract does on a made-up run: it writes no
# signature, the gem reads the classes it names, and it stops the run when
# the conformance saw another class.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "form_attributes"

class FormAttributesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::ParcelForm\nend\n"
  SOURCES = Contracts::FormAttributes.premises.keys.to_h { [_1, { gem: "activemodel-0.0.0", sha256: "f" * 64 }] }.freeze
  SEEN = Contracts::FormAttributes::SEEN.transform_keys(&:to_sym)

  def test_it_forwards_the_reader_and_writes_no_signature
    text, = written("form_attributes", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal [{ method: "ActiveModel::Attributes#attribute", by: Contracts::FormAttributes::BY }], Contracts::FormAttributes.forwards
  end

  # The gem writes for each type class what the contract holds it to.
  def test_the_types_are_the_ones_the_gem_reads
    require_relative "../../../../../lib/sigfactory/booted/forms"
    names = { "bool" => %w[FalseClass TrueClass] }
    Sigfactory::Forms::READS.each do |klass, type|
      seen = Contracts::FormAttributes::READS.fetch(klass.delete_prefix("ActiveModel::Type::").gsub(/(?<!^)([A-Z])/, '_\1').downcase)
      assert_equal seen - ["NilClass"], names.fetch(type) { [type.delete_prefix("::")] }, klass
    end
  end

  def test_another_class_stops_the_run
    seen = { reads: SEEN[:reads].merge("integer" => %w[Integer String]) }
    assert_raises(RuntimeError) { written("form_attributes", text: BEFORE, sources: SOURCES, seen:) }
  end
end
