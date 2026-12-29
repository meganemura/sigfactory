# frozen_string_literal: true

require "minitest/autorun"
require_relative "choice"

class ChoiceTest < Minitest::Test
  def test_discovery_and_holdout
    { and: 1, or: 2 }.each do |op, rule|
      assert_equal [rule], Chain::Choice.discover(op, [nil, true])
      assert_equal [rule], Chain::Choice.discover(op, [false, 0, "", [], Object.new])
    end
  end

  def test_short_circuit
    scan = Chain::Choice.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def sale; true || 1; end
        def price; false && unknown; end
        def label; unknown || "a"; end
        def item; false && 1 || "a"; end
      end
    RUBY
    puzzle = Chain::Backbone.new(scan.build)
    low, high = [false, true].map { scan.solve(puzzle, _1) }
    assert_equal ["true"], puzzle.labels(high.fetch("m:::Shop#sale"))
    assert_equal ["false"], puzzle.labels(high.fetch("m:::Shop#price"))
    assert_equal 0, low.fetch("m:::Shop#label")
    assert_equal ["::String"], puzzle.labels(low.fetch("m:::Shop#item"))
  end
end
