# frozen_string_literal: true

require "minitest/autorun"
require_relative "discovery"

class DiscoveryTest < Minitest::Test
  D = Chain::Discovery

  def test_cover
    { join: [%i[string], %i[producer ordinary consumer]],
      first: [%i[element nil], %i[producer consumer rows]] }.each do |task, rule|
      rows = D.samples(task)
      assert_equal [rule], D.solve(rows)
      assert_nil D.counter(D.samples(task, held: true), *rule)
      guards = rule.last
      [1, 2].each do |n|
        guards.combination(n) { |drop| assert D.counter(rows, rule.first, guards - drop) }
      end
      D::FORMS.each do |form|
        solutions = D.discover(rows, form)
        (0..4).each do |n|
          D::FLAGS.combination(n) do |choice|
            assert_equal D.counter(rows, form, choice).nil?, solutions.any? { (_1 - choice).empty? }
          end
        end
      end
    end
    assert_raises(RuntimeError) { D.solve([]) }
  end
end
