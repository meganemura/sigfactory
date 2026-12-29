# frozen_string_literal: true

require "minitest/autorun"
require_relative "cross_drop"

class CrossDropTest < Minitest::Test
  def test_separate_checks_do_not_imply_joint_survival
    masks = { a: 1, b: 1 }
    refute Chain::CrossDrop.stable?([[:a], [:b]], masks, 1, 3)
    assert Chain::CrossDrop.stable?([[:a, :b], [:a, :b]], masks, 1, 3)
  end

  def test_exhaustive_against_rival_witnesses
    masks = { a: 3, b: 5, c: 9 }
    masks.keys.combination(2).to_a.repeated_permutation(3) do |groups|
      expected = groups.each_index.all? do |i|
        masks.keys.all? do |name|
          [2, 4, 8].all? do |rival|
            groups.each_index.any? do |j|
              i != j && groups[j].any? { |n| name != n && (masks[n] & rival).zero? }
            end
          end
        end
      end
      assert_equal expected, Chain::CrossDrop.stable?(groups, masks, 1, 15)
    end
  end
end
