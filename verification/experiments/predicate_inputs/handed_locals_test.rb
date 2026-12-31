# frozen_string_literal: true

require_relative "predicate_cases"
require_relative "../../../lib/sigfactory/reflect"
require_relative "../../../lib/sigfactory/booted/handed_locals"

class HandedLocalsPredicateTest < Minitest::Test
  include PredicateCases

  def test_comparison_inputs
    locals = Sigfactory::HandedLocals
    each_input do |expected, match, converter|
      tree = Ripper.sexp(match ? "render 1" : "other 1")
      tree[1][0][1][0] = converter if expected.nil?
      observe(locals, :render?, expected) { locals.new([tree]) }
    end
  end
end
