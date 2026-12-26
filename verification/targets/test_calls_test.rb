# frozen_string_literal: true

# Check the denominator without booting an application.
require "minitest/autorun"
require_relative "test_calls"

class TestCallsTest < Minitest::Test
  Project = Struct.new(:checked_files) do
    def call_files(paths)
      paths.map do |path|
        { "path" => path, "status" => "typed", "calls" => [
          { "kind" => "typed", "receiver_type" => "::Book" },
          { "kind" => "typed", "receiver_type" => "::_Needs_title" },
          { "kind" => "untyped" }, { "kind" => "no_method" }
        ] }
      end
    end
  end

  def test_both_test_trees_without_application_calls
    paths = %w[test/book_test.rb spec/book_spec.rb]
    report = TestCalls.measure(Project.new(paths + %w[app/book.rb test/data.yml]), paths)
    assert_equal [2, 2, 2, 2, 8, 25.0], report.values_at(:typed, :interface, :untyped, :error, :total, :percentage)
  end

  def test_chained_calls_count_the_last_untyped_receiver
    link = { "type" => "untyped", "node" => "send" }
    source = { "type" => "untyped", "node" => "ivar" }
    typed = { "type" => "::Book", "node" => "lvar" }
    calls = [
      { "kind" => "untyped", "receiver_chain" => [link, source] },
      { "kind" => "untyped", "receiver_chain" => [source] },
      { "kind" => "untyped", "receiver_chain" => [link, typed] },
      { "kind" => "untyped" },
      { "kind" => "typed" }
    ]
    report = TestCalls.roots([{ "status" => "typed", "calls" => calls }])
    assert_equal({ "ivar" => 2, "send" => 1, "unknown" => 1 }, report)
  end

  def test_a_missing_checker_response_is_incomplete
    project = Project.new(%w[spec/book_spec.rb])
    def project.call_files(_paths) = []

    report = TestCalls.measure(project, project.checked_files)
    assert_equal 1, report[:unread]
    assert_nil report[:percentage]
  end

  def test_excluded_source_prevents_a_complete_result
    report = TestCalls.measure(Project.new(%w[test/book_test.rb]), %w[test/book_test.rb spec/book_spec.rb])
    assert_equal 1, report[:unread]
    assert report[:incomplete]
    assert_nil report[:percentage]
  end
end
