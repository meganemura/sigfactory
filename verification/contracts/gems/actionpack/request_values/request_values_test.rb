# frozen_string_literal: true

# What the request values contract does on a made-up run: it writes no
# signature, the gem writes the classes it names, and it stops the run
# when the conformance saw another class.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "request_values"

class RequestValuesTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::ParcelsController\nend\n"
  SOURCES = Contracts::RequestValues.premises.keys.to_h { [_1, { gem: "#{_1}-0.0.0", sha256: "f" * 64 }] }.freeze
  SEEN = Contracts::RequestValues::SEEN.transform_keys(&:to_sym)

  def test_it_forwards_the_parameters_and_writes_no_signature
    text, = written("request_values", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal [{ method: "ActionDispatch::Http::Parameters#parameters", by: Contracts::RequestValues::BY }], Contracts::RequestValues.forwards
  end

  # The gem writes a type for each class that the contract holds a value to.
  def test_the_types_are_the_ones_the_gem_writes
    require_relative "../../../../../lib/sigfactory/request_values"
    assert_equal Contracts::RequestValues::READ, Sigfactory::RequestValues::METHOD
    types = Contracts::RequestValues::CLASSES.keys.map { |name| { "NilClass" => "nil", "TrueClass" => "bool", "FalseClass" => "bool", "Array" => "::Array[untyped]" }.fetch(name, "::#{name}") }
    assert_equal types.uniq.sort, Sigfactory::RequestValues::TYPES.sort
  end

  def test_another_class_stops_the_run
    assert_raises(RuntimeError) { written("request_values", text: BEFORE, sources: SOURCES, seen: { **SEEN, json: SEEN[:json] + ["Date"] }) }
  end
end
