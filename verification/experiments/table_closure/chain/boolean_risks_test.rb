# frozen_string_literal: true

require "minitest/autorun"
require_relative "boolean_risks"

class BooleanRisksTest < Minitest::Test
  def test_same_named_predicate_can_return_other_values
    {"return nil if unavailable; true"=>:nil,"1"=>:literal,"record"=>:unknown,
     "true"=>:only_bool}.each do |expr,expected|
      node = Prism.parse("def ready?; #{expr}; end").value.statements.body.first
      assert_equal expected,Chain::BooleanRisks.risk(node)
    end
  end
end
