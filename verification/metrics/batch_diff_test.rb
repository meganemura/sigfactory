# frozen_string_literal: true

require "minitest/autorun"
require_relative "batch_diff"

class BatchDiffTest < Minitest::Test
  def source(*rows)
    "Item.insert_all([#{rows.map { |i,a,p| "{id: #{i}, alternate: #{a}, payload: #{p}}" }.join(",")}])"
  end

  def test_swaps
    a, b, c, d = [1,1,0], [2,2,0], [1,2,0], [3,3,0]
    assert_equal :preserved_for_all_initial_tables, BatchDiff.classify(source(d,a,b,c), source(d,b,a,c))
    assert_equal :changed_on_empty_table, BatchDiff.classify(source(c,a,b), source(a,c,b))
    assert_equal :changed_on_empty_table, BatchDiff.classify(source(a,[1,1,7]), source([1,1,7],a))
    witness = nil
    verdict = BatchDiff.classify(source(a,c,b), source(a,b,c)) { |rows| witness = rows }
    assert_equal :changed_on_witness, verdict
    assert_equal [[1_000_000_000,1,0]], witness
    assert_equal :preserved_for_all_initial_tables, BatchDiff.classify(source(c,c,b), source(c,b,c))
  end

  def test_refusals
    x = source([1,1,0],[2,2,0])
    y = source([2,2,0],[1,1,0])
    [x, y.sub("Item", "Other"), y.sub("1", "value"), y.sub("1", "01"),
     y + "; run", y.sub("])", "], unique_by: :id)"), "def"].each do |candidate|
      assert_equal :unsupported, BatchDiff.classify(x, candidate)
    end
  end
end
