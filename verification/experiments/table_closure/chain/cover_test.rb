# frozen_string_literal: true

require "minitest/autorun"
require_relative "owners"

class CoverTest < Minitest::Test
  def test_all_three_by_three_graphs
    keys = [0, 1, 2]
    choices = (0..3).flat_map { keys.combination(_1).to_a }
    512.times do |mask|
      graph = keys.to_h { |k| [k, keys.select { |j| mask[3 * k + j] == 1 }] }
      exact = choices.filter_map do |direct|
        remaining = graph.except(*direct).values
        direct.size + remaining.flatten.uniq.size unless remaining.any?(&:empty?)
      end.min
      result = Chain::Cover.new(graph).solve
      assert_equal exact, result[:direct].size + result[:bodies].size
    end
  end

  def test_unknown_ancestor_blocks_reuse
    modules = {
      "Shop" => { "class" => true, "objects" => %w[Shop Missing], "methods" => { "title" => 0 } },
      "Sale" => { "class" => true, "objects" => %w[Sale Shop], "methods" => {} }
    }
    owners = Chain::Owners.new(modules, %w[title price])
    assert_equal :single, owners.bucket("title")
    assert_equal :unknown_chain, owners.bucket("price")
    calls = { a: "title", b: "title", c: "price" }
    result = owners.compare(calls, calls.transform_values { [] })
    assert_equal 1, result[:forced]
    assert_equal 1, result[:shared]
    assert_equal 2, result[:cost]
  end
end
