# frozen_string_literal: true

require "minitest/autorun"

class ApprovedAppsTest < Minitest::Test
  def test_gitlink_rows_match_submodules
    modules = File.read(File.expand_path("../../.gitmodules", __dir__))
    expected = modules.scan(%r{path = verification/targets/(\S+)\s+url = https://github.com/(\S+)\.git})
    table = File.read(File.join(__dir__, "APPROVED_APPS.md"))
    actual = table.scan(/^\| (\S+) \| (\S+) \| Gitlink \|/).map(&:reverse)
    refute_empty expected
    assert_equal expected.sort, actual.sort
  end
end
