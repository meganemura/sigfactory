# frozen_string_literal: true

require "minitest/autorun"
require_relative "truth"

class TruthTest < Minitest::Test
  def test_nested_filters
    scan = Chain::Truth.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def sale; nil || 1; end
        def buy; true && false; end
        def item; nil || false || "a"; end
        def price; unknown && 1; end
      end
    RUBY
    puzzle = Chain::Backbone.new(scan.build)
    table = Chain::Truth.solve(puzzle, full: true, guarded: true)
    assert_equal ["::Integer"], puzzle.labels(table.fetch("m:::Shop#sale"))
    assert_equal ["false"], puzzle.labels(table.fetch("m:::Shop#buy"))
    assert_equal ["::String"], puzzle.labels(table.fetch("m:::Shop#item"))
    assert_equal %w[nil false ::Integer], puzzle.labels(table.fetch("m:::Shop#price"))
  end

  def test_flat_union
    assert_equal %w[true false ::Integer nil], Chain::Truth.parse("(bool | ::Integer)?")
    assert_nil Chain::Truth.parse("::Array[true | nil]")
  end
end
