# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_witnesses"

class PredicateWitnessesTest < Minitest::Test
  def test_predicate_name_does_not_constrain_returns
    shape = lambda do |body|
      node = Prism.parse("def ready?(x); #{body}; end").value.statements.body.first
      Chain::PredicateWitnesses.shape(node)
    end
    assert_equal :literal,shape.call("return :pending if x; true")
    assert_equal :nil_path,shape.call("true if x")
    assert_equal :boolean,shape.call("x ? true : false")
    assert_equal :unknown,shape.call("x.ready?")
  end
end
