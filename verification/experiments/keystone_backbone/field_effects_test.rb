# frozen_string_literal: true

require "minitest/autorun"
require_relative "field_effects"

class FieldEffectsTest < Minitest::Test
  def test_return_arm
    source = <<~SHOP
      class Shop
        def price(a: nil, b: nil) = a || b
        def load
          return if !(@item = lookup) || @item.invalid?
          return log_error if blocked?
          price(a: @item)
        end
      end
    SHOP
    counts = Hash.new(0)
    FieldEffects.measure(source, counts, trust: [:guard])
    assert_equal 1, counts[[:middle, :missing]]
    assert_equal 0, counts[:retained]
    counts.clear
    FieldEffects.measure(source, counts, trust: %i[guard middle])
    assert_equal 1, counts[:retained]
  end

  def test_all_transitions
    labels = %w[nil ::Integer ::String]
    gates = [true, false].product(labels)
    edges = labels.product(labels)
    counts = Hash.new(0)
    (0..gates.size).each do |g|
      gates.combination(g) do |guard|
        (0..edges.size).each do |n|
          edges.combination(n) do |later|
            models = guard.product(later).select { |(stop, x), (y, _)| !stop && x == y }
            actual = FieldEffects.results(guard, later)
            counts[actual.first] += 1
            live = guard.select { |stop, _| !stop }.map(&:last)
            filtered = later.select { |state, _| live.include?(state) }.map(&:last).uniq
            assert_equal models.map { _1.last.last }.uniq.sort, filtered.sort
            if models.empty?
              assert_equal [:empty], actual
            elsif models.any? { _1.last.last != models.first.last.last }
              assert_equal [:alternative], actual
            else
              assert_equal models.first.last.last, actual.last
            end
            next unless actual.first == :extra
            assert_equal actual, FieldEffects.results(guard + [[true, "::Fresh"]], later + [["::Fresh", "::Fresh"]])
            assert_equal [:alternative], FieldEffects.results(guard, later + [[models.first.first.last, "::Fresh"]])
          end
        end
      end
    end
    assert_equal [5832, 3048, 20432, 3456], counts.values_at(:empty, :forward, :alternative, :extra)
  end
end
