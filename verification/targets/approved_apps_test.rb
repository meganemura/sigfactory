# frozen_string_literal: true

require "minitest/autorun"
require "open3"

class ApprovedAppsTest < Minitest::Test
  def test_gitlink_rows_match_submodules
    modules = File.read(File.expand_path("../../.gitmodules", __dir__))
    table = File.read(File.join(__dir__, "APPROVED_APPS.md"))
    expected = target_rows(modules)
    refute_empty expected
    assert_equal expected, gitlink_rows(table)
  end

  def test_url_before_path_and_non_adjacent_keys
    modules = <<~CONFIG
      [submodule "fixture"]
        url = https://github.com/example/fig # no suffix
        branch = main
        path = verification/targets/fig
    CONFIG
    expected = target_rows(modules)
    assert_equal [["fig", "example/fig"]], expected
    refute_equal expected, gitlink_rows("")
    assert_equal expected, gitlink_rows("|example/fig | fig| Gitlink | Isolated verification |")
  end

  private

  def target_rows(modules)
    output, error, status = Open3.capture3("git", "config", "--no-includes", "-z", "-f", "-", "--list", stdin_data: modules)
    assert status.success?, error
    sections = {}
    output.split("\0").each do |entry|
      key, value = entry.split("\n", 2)
      next unless key.start_with?("submodule.")

      section, _, field = key.rpartition(".")
      (sections[section] ||= {})[field] = value
    end
    sections.values.filter_map do |fields|
      path = fields.fetch("path")
      next unless path.start_with?("verification/targets/")

      repo = fields.fetch("url").delete_prefix("https://github.com/").delete_suffix(".git")
      [path.delete_prefix("verification/targets/"), repo]
    end.sort
  end

  def gitlink_rows(table)
    table.lines.filter_map do |line|
      _, repo, name, revision = line.split("|").map(&:strip)
      [name, repo] if revision == "Gitlink"
    end.sort
  end
end
