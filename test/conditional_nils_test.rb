# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/conditional_nils"

# The types that stand on a method which keeps a value under a condition.
class ConditionalNilsTest < Minitest::Test
  Nils = Sigfactory::ConditionalNils
  Results = Sigfactory::Results
  Parameters = Sigfactory::Parameters
  MAY = "::Customer | nil"

  def test_a_type_without_its_nil
    { "::Order | nil" => "::Order", "::Order?" => "::Order", "nil | ::Order" => "::Order", "nil" => "nil", "::Order" => "::Order",
      "::Array[(::Order | nil)]" => "::Array[(::Order)]", "[::Order?, ::Integer]" => "[::Order, ::Integer]", "{ ?a: ::Order? }" => "{ ?a: ::Order }", "{ a: ::Order }?" => "{ a: ::Order }" }.each { |type, bare| assert_equal bare, Nils.bare(type) }
  end

  def test_only_a_row_that_the_others_decide_otherwise_loses_its_nil
    told = Nils.told(decisions(MAY), decisions(nil))
    assert_equal ["::Customer", MAY], told.methods.map(&:type)
    assert_equal ["::Customer", MAY], told.variables.map(&:type)
    assert_equal ["::Customer", MAY], told.parameters.map(&:type)
    assert_equal [["::Customer"], [MAY]], told.blocks.map(&:types)
    assert_equal decisions(MAY), Nils.told(decisions(MAY), decisions(MAY))
    assert_equal decisions(nil), Nils.told(decisions(nil), decisions(MAY))
  end

  private

  # A row of a desk with the type, and one of the same name on a shelf with
  # a nil of its own.
  def decisions(type)
    each = { "::Desk" => type, "::Shelf" => MAY }
    Results::NONE.with(
      methods: each.map { |owner, own| Results::Decision.new(owner:, name: "customer", singleton: false, type: own, reason: nil, pure: false, steady: false, takes: nil) },
      variables: each.map { |owner, own| Results::Variable.new(owner:, name: "@customer", type: own, reason: nil) },
      parameters: each.map { |owner, own| Parameters::Decision.new(owner:, method: "greet", parameter: "who", type: own, reason: nil) },
      blocks: each.map { |owner, own| Results::Block.new(owner:, name: "with", singleton: false, types: [own || "untyped"]) }
    )
  end
end
