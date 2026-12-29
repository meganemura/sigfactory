# frozen_string_literal: true

require "minitest/autorun"
require_relative "profile_check"

class RequirementsTest < Minitest::Test
  def test_assignment_and_scope
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def a(x) = x.label
        def b(y) = y.label
        def c(x)
          x = other
          x.label
        end
        def d(x) = x&.label
        def e(x) = list.map { |x| x.label }
        def f(x) = x.label(1)
      end
    RUBY
    scan = Chain::Requirements.new
    scan.scan(tree)
    scan.build
    rows = scan.profiles
    assert_equal :assigned, rows.fetch("p:::Shop#c(x)").first
    assert_equal :no_simple_send, rows.fetch("p:::Shop#d(x)").first
    assert_equal :scope_or_default, rows.fetch("p:::Shop#e(x)").first
    report = Chain::Requirements.report(rows.values)
    assert_equal 3, report[:with_calls]
    assert_equal 2, report[:distinct]
    assert_equal 2, report[:shared_slots]
  end

  def test_disagreement_is_not_a_type
    rows = [[:only_send, [[:label, 0]], "::String"], [:mixed, [[:label, 0]], "::Integer"]]
    assert_equal({different: 2}, Chain::ProfileCheck.measure(rows)[:checks])
  end
end
