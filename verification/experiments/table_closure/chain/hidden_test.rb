# frozen_string_literal: true

require "minitest/autorun"
require_relative "hidden"

class HiddenTest < Minitest::Test
  def test_optional_input_and_control_flow_leave_equations_unchanged
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label(item = nil) = item.name
        def cost(item)
          return 0 unless item
          item.price
        end
      end
    RUBY
    original, extended = [false, true].map do |mode|
      scan = Chain::Hidden.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
      scan.extended = mode
      scan.scan(tree)
      scan.build
      scan
    end
    assert_equal original.graph.rows, extended.graph.rows
    assert_equal 0, original.report[:projection][:candidates]
    assert_equal 2, extended.report[:projection][:candidates]
    assert_equal 2, extended.report[:projection][:disjoint]
    assert_empty extended.graph.close
  end

  def test_relaxed_reachability_with_every_seed_subset
    keys = %i[item price label]
    512.times do |mask|
      options = keys.to_h { [_1, Set.new] }
      keys.product(keys).each_with_index { |(x, y), i| options[x] << y if mask[i] == 1 }
      bounds = Chain::Hidden.new.projection(options)
      (0..3).each do |k|
        keys.combination(k) do |seeds|
          known = seeds.to_set
          3.times { options.each { |x, ys| known << x unless known.disjoint?(ys) } }
          count = known.size - k
          assert_operator count, :<=, bounds[:upper]
          assert_operator count, :<=, bounds[:candidates] - bounds[:isolated_loops] - [bounds[:disjoint] - k, 0].max
        end
      end
    end
  end
end
