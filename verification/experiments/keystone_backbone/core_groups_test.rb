# frozen_string_literal: true

require "minitest/autorun"
require_relative "core_groups"

class CoreGroupsTest < Minitest::Test
  def test_paths
    (1..18).each do |m|
      rows = CorePaths.build(m)
      groups = CoreGroups.partition(rows)
      assert_equal 4, groups.size
      assert CoreGroups.certificate?(rows, groups)
    end
  end

  def test_merge_and_block
    base = CoreBound.build([1, 1, 2, 2, 4, 4])
    [[2, 2, 4, 4], [2, 2, 4, 1, 4], [2, 4]].each do |prefix|
      col = [1] + prefix + [1] * (12 - prefix.size)
      rows = base.zip(col).map { |r, b| r + [b] }
      groups = CoreGroups.partition(rows)
      assert CoreGroups.certificate?(rows, groups)
      assert_equal 5, groups.size unless prefix.size == 2
    end
  end

  def test_singleton_reduction
    base = CoreBound.build([1, 1, 2, 2, 4])
    [1, 2, 4].repeated_permutation(6) do |suffix|
      contacts = [1, 2, 4, 2, 4] + suffix
      rows = base.zip(contacts).map { |r, b| r + [b] }
      groups = CoreGroups.partition(rows)
      assert CoreGroups.certificate?(rows, groups)
      selected = CoreGroups.small_rows(rows, groups)
      assert_operator selected.size, :<=, 13
      assert_operator CoreBound.survivors(rows.values_at(*selected)), :>, 0
    end
  end

  def test_separate_contacts
    rows = CoreBound.build([1, 1, 2, 2, 4])
    rows[9][0] = 1
    rows[10][0] = 2
    rows << [1, 1, 1, 2, 2, 4] << [2, 1, 1, 2, 2, 4]
    rows.each_with_index { |r, i| r.concat(i == 0 ? [4, 4] : [2, 2]) }
    rows[11][-2] = 1
    rows[12][-1] = 1
    rows[9][-2] = 4
    rows[10][-1] = 4
    groups = CoreGroups.partition(rows)
    assert CoreGroups.certificate?(rows, groups)
    assert_equal 5, groups.size
    selected = CoreGroups.small_rows(rows, groups)
    assert_equal 12, CoreBound.survivors(rows.values_at(*selected))
  end
end
