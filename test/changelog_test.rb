# frozen_string_literal: true

require "minitest/autorun"
require "hegel"
require "open3"
require "tmpdir"
require "fileutils"

load File.expand_path("../bin/changelog", __dir__)

# Each change writes its CHANGELOG entry in a file of its own, and a release
# gathers them, so that pull requests do not conflict on CHANGELOG.md.
class ChangelogTest < Minitest::Test
  include Hegel::Syntax::Methods

  OLD = "# Changelog\n\n## [Unreleased]\n\n- Held a.\n- Held b.\n\n## [0.3.0] - 2026-12-13\n\n- Old.\n"

  def entry(name, text) = Changelog::Entry.new(name: name, text: text)

  # The section release.yml reads: from the version's heading to the next "## ".
  def section(text, version)
    lines = text.lines.drop_while { !_1.start_with?("## [#{version}]") }.drop(1)
    lines.take_while { !_1.start_with?("## ") }.join
  end

  def test_release_puts_the_entries_and_the_held_lines_under_the_version
    released = Changelog.release(OLD, [entry("b.md", "- New b.\n"), entry("a.md", "- New a.\n  More of a.\n")], "0.4.0", "2026-12-20")
    assert_equal <<~MD, released
      # Changelog

      ## [Unreleased]

      ## [0.4.0] - 2026-12-20

      - New b.
      - New a.
        More of a.
      - Held a.
      - Held b.

      ## [0.3.0] - 2026-12-13

      - Old.
    MD
  end

  def test_release_keeps_every_line_and_leaves_unreleased_empty
    Hegel.test(test_cases: 60, seed: 1532) do |tc|
      count = tc.draw(integers(min_value: 0, max_value: 4))
      texts = Array.new(count) do |i|
        more = tc.draw(booleans) ? "  continued #{i}\n" : ""
        "- entry #{i}\n#{more}"
      end
      held = tc.draw(booleans) ? "- Held.\n" : ""
      old = "# Changelog\n\n## [Unreleased]\n\n#{held}\n## [0.3.0] - 2026-12-13\n\n- Old.\n"
      entries = texts.each_with_index.map { |text, i| entry("#{i}.md", text) }
      if texts.empty? && held.empty?
        assert_raises(ArgumentError) { Changelog.release(old, entries, "0.4.0", "2026-12-20") }
      else
        released = Changelog.release(old, entries, "0.4.0", "2026-12-20")
        assert_equal (texts.join + held).lines.sort, section(released, "0.4.0").lines.reject { _1 == "\n" }.sort
        assert_equal "\n", section(released, "Unreleased")
        assert_equal section(old, "0.3.0"), section(released, "0.3.0")
      end
    end
  end

  def test_release_refuses_a_version_that_is_there
    assert_raises(ArgumentError) { Changelog.release(OLD, [entry("a.md", "- A.\n")], "0.3.0", "2026-12-20") }
  end

  def test_an_entry_is_a_list
    assert_empty Changelog.problems(entry("a.md", "- One.\n  Two.\n\n- Three.\n"))
    assert_equal ["a.md is empty"], Changelog.problems(entry("a.md", "\n"))
    assert_equal ["a.md does not start with \"- \"", "a.md:1 is neither a list item nor indented under one"],
      Changelog.problems(entry("a.md", "### Fixed\n"))
    assert_equal ["a.md:2 is neither a list item nor indented under one"], Changelog.problems(entry("a.md", "- One.\n## [0.9.0]\n"))
  end

  def test_the_command_moves_the_files_into_the_changelog
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "changelog/unreleased"))
      File.write(File.join(dir, "CHANGELOG.md"), OLD)
      File.write(File.join(dir, "changelog/unreleased/a.md"), "- New a.\n")
      File.write(File.join(dir, "changelog/unreleased/.keep"), "")
      out, err = capture_io { assert_equal 0, Changelog.main(["check"], dir) }
      assert_equal "- New a.\n- Held a.\n- Held b.\n", out
      assert_empty err
      capture_io { assert_equal 0, Changelog.main(["release", "0.4.0"], dir) }
      assert_equal ["changelog/unreleased/.keep"], Dir.glob("changelog/unreleased/*", File::FNM_DOTMATCH, base: dir).reject { _1.end_with?("/.") }
      assert_equal "\n- New a.\n- Held a.\n- Held b.\n\n", section(File.read(File.join(dir, "CHANGELOG.md")), "0.4.0")
    end
  end

  def test_a_summary_takes_the_place_of_the_entries_and_links_them
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "changelog/unreleased"))
      File.write(File.join(dir, "CHANGELOG.md"), OLD)
      File.write(File.join(dir, "changelog/unreleased/a.md"), "- New a, see [a](docs/a.md).\n")
      File.write(File.join(dir, "changelog/next.md"), "Short.\n\n### What is new\n\n- A.\n")
      capture_io { assert_equal 0, Changelog.main(["release", "0.4.0"], dir) }
      assert_equal <<~MD, section(File.read(File.join(dir, "CHANGELOG.md")), "0.4.0")

        Short.

        ### What is new

        - A.

        ### Every change

        [The full list](https://github.com/meganemura/sigfactory/blob/v0.4.0/changelog/0.4.0.md) has each change on its own.

      MD
      assert_equal "# Every change in 0.4.0\n\n- New a, see [a](../docs/a.md).\n- Held a.\n- Held b.\n", File.read(File.join(dir, "changelog/0.4.0.md"))
      refute_path_exists File.join(dir, "changelog/next.md")
      assert_empty Dir[File.join(dir, "changelog/unreleased/*.md")]
    end
  end

  def test_a_summary_that_release_yml_would_not_read_whole_is_refused
    ["", "\n", "Short.\n\n## What is new\n"].each do |summary|
      assert_raises(ArgumentError, summary) { Changelog.release(OLD, [], "0.4.0", "2026-12-20", summary: summary) }
    end
  end

  def test_notes_too_long_for_a_github_release_need_a_summary
    long = [entry("a.md", "- #{"a" * Changelog::NOTES_LIMIT}\n")]
    error = assert_raises(ArgumentError) { Changelog.release(OLD, long, "0.4.0", "2026-12-20") }
    assert_match(%r{Write a summary in changelog/next.md}, error.message)
    assert_includes Changelog.release(OLD, long, "0.4.0", "2026-12-20", summary: "Short."), "Short."
  end

  def test_release_yml_stops_at_the_same_length
    workflow = File.read(File.join(Changelog::ROOT, ".github/workflows/release.yml"))
    assert_includes workflow, "-gt #{Changelog::NOTES_LIMIT} ]"
  end

  def test_check_entries_needs_no_release_notes_and_rejects_a_paragraph
    Dir.mktmpdir do |root|
      dir = File.join(root, "changelog/unreleased")
      FileUtils.mkdir_p(dir)
      path = File.join(dir, "change.md")
      File.write(path, "Loose paragraph\n")
      _, errors = capture_io { assert_equal 1, Changelog.main(["check-entries"], root) }
      assert_includes errors, "change.md:1"
      File.write(path, "- An entry\n  with a continuation.\n")
      assert_equal ["", ""], capture_io { assert_equal 0, Changelog.main(["check-entries"], root) }
    end
  end

  def test_the_entries_in_this_repository_are_lists
    assert_empty Changelog.entries(release_order: false).flat_map { Changelog.problems(_1) }
  end
end
