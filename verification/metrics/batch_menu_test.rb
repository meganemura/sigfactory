# frozen_string_literal: true

require_relative "batch_diff_test"
require_relative "batch_menu"

class BatchDiffTest
  def test_menu
    a, b, c = [1,1,0], [2,2,0], [1,2,0]
    left, right = source(a,c,b), source(a,b,c)
    assert_equal :no_witness_found, BatchMenu.search(left, right, [source(a), source(b)])
    blocker = [3,1,0]
    assert_equal :changed_from_menu, BatchMenu.search(left, right, [source(a), source(blocker)]) { |steps|
      assert_equal [blocker], steps
    }
    assert_equal :changed_from_menu, BatchMenu.search(source(a,c), source(c,a), [])
    [left, source(a).sub("Item", "Other"), "run"].each do |bad|
      assert_equal :unsupported, BatchMenu.search(left, right, [bad])
    end
  end
end
