# frozen_string_literal: true

require_relative "batch_diff_test"
require_relative "batch_menu"

class BatchDiffTest
  def test_menu
    a, b, c = [1,1,0], [2,2,0], [1,2,0]
    left, right = source(a,c,b), source(a,b,c)
    assert_equal :preserved_from_menu, BatchMenu.search(left, right, [source(a), source(b), source(a), source(c)])
    assert_equal :no_witness_found, BatchMenu.search(left, right, (4..8).map { |i| source([i,i,0]) })
    blocker = [3,1,0]
    # Simulate a Ruby search that silently misses every difference.
    blind = Object.new.extend(BatchMenu)
    def blind.stored(*) = []
    logs = capture_subprocess_io do
      assert_raises(RuntimeError) { blind.search(left, right, [source(blocker)]) }
    end
    assert_includes logs.join, "Tactic `decide` proved that the proposition"
    assert_equal :changed_from_menu, BatchMenu.search(left, right, [source(a), source(blocker)]) { |steps|
      assert_equal [blocker], steps
    }
    assert_equal :changed_from_menu, BatchMenu.search(source(a,c), source(c,a), [])
    [left, source(a).sub("Item", "Other"), "run"].each do |bad|
      assert_equal :unsupported, BatchMenu.search(left, right, [bad])
    end
  end
end
