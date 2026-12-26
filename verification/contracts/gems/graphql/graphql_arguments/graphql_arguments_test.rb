# frozen_string_literal: true

# What the GraphQL arguments contract does on a made-up run: it writes no
# signature, the gem reads the classes it names, and it stops the run when
# the conformance saw another class.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "graphql_arguments"

class GraphqlArgumentsTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::SendParcel\nend\n"
  SOURCES = Contracts::GraphqlArguments.premises.keys.to_h { [_1, { gem: "graphql-0.0.0", sha256: "f" * 64 }] }.freeze
  SEEN = Contracts::GraphqlArguments::SEEN.transform_keys(&:to_sym)

  def test_it_forwards_the_call_of_resolve_and_writes_no_signature
    text, = written("graphql_arguments", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_equal [{ method: "GraphQL::Schema::Resolver#call_resolve", by: Contracts::GraphqlArguments::BY }], Contracts::GraphqlArguments.forwards
  end

  # The gem writes for each scalar what the contract holds it to.
  def test_the_types_are_the_ones_the_gem_reads
    require_relative "../../../../../lib/sigfactory/booted/graphql_arguments"
    Sigfactory::GraphqlArguments::GIVES.each do |klass, type|
      seen = Contracts::GraphqlArguments::CASTS.fetch(klass.delete_prefix("GraphQL::Types::"))
      assert_equal seen, type == "bool" ? %w[FalseClass TrueClass] : [type.delete_prefix("::")], klass
    end
  end

  def test_another_class_stops_the_run
    seen = { **SEEN, required: SEEN[:required].merge("Int" => %w[Integer NilClass]) }
    assert_raises(RuntimeError) { written("graphql_arguments", text: BEFORE, sources: SOURCES, seen:) }
  end
end
