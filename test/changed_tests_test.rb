# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"
require "changed_tests"

# `bin/test --changed` has to run what a change writes, committed or not,
# and the tests named after the code it writes.
class ChangedTestsTest < Minitest::Test
  TESTS = %w[test/cli_test.rb test/hegel/places_test.rb test/place_types_test.rb test/places_shop_test.rb test/places_test.rb test/probe_tool_test.rb].freeze

  def test_a_file_of_lib_brings_the_tests_of_its_name
    assert_equal %w[test/hegel/places_test.rb test/places_shop_test.rb test/places_test.rb], ChangedTests.among(["lib/sigfactory/names/places.rb"], TESTS)
  end

  def test_a_change_to_the_edit_format_runs_the_readers
    direct = Dir.chdir(File.expand_path("..", __dir__)) do
      Dir["test/**/*_test.rb"].select { |path| File.read(path).match?(/\.edits\(/) }
    end
    readers = direct | %w[test/literal_shapes_test.rb test/saved_records_test.rb]
    assert_equal readers, ChangedTests.among(["lib/sigfactory/filtered_lists.rb"], readers + TESTS)
  end

  def test_a_tool_and_a_test_bring_their_tests
    assert_equal %w[test/cli_test.rb test/probe_tool_test.rb], ChangedTests.among(["bin/probe", "test/cli_test.rb"], TESTS)
  end

  def test_shipped_contracts_also_need_the_shop_assumption_count
    assert ChangedTests.assumptions?(["lib/sigfactory/contracts/activesupport/made_texts.json"])
    refute ChangedTests.assumptions?(["verification/contracts/gems/activesupport/made_texts.rb", "test/contracts_test.rb"])
  end

  def test_docs_bring_none
    assert_empty ChangedTests.among(["docs/places.md", "changelog/unreleased/places.md"], TESTS)
  end

  def test_the_paths_are_the_branchs_own_with_what_is_not_committed
    Dir.mktmpdir do |dir|
      git = ->(*arguments) { assert_equal true, Open3.capture2e("git", "-c", "user.name=a", "-c", "user.email=a@example.com", *arguments, chdir: dir).last.success?, arguments.inspect }
      write = ->(name, text = name) { File.write(File.join(dir, name), text) }
      git.call("init", "-q", "-b", "main")
      write.call("kept.rb")
      write.call("edited.rb")
      git.call("add", ".")
      git.call("commit", "-qm", "one")
      git.call("switch", "-qc", "topic")
      write.call("committed.rb")
      git.call("add", ".")
      git.call("commit", "-qm", "two")
      git.call("switch", "-q", "main")
      write.call("of_main.rb")
      git.call("add", ".")
      git.call("commit", "-qm", "three")
      git.call("switch", "-q", "topic")
      write.call("edited.rb", "other")
      write.call("new.rb")
      assert_equal %w[committed.rb edited.rb new.rb], ChangedTests.paths("main", root: dir).sort
    end
  end
end
