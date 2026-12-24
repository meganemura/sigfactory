# frozen_string_literal: true

require "test_helper"
require "open3"
require "spread"
require "rbconfig"

# bin/test runs the tests in several processes. What it says of them must be
# what one process says.
class SpreadTest < Minitest::Test
  TESTS = <<~RUBY
    class SomeTest < Minitest::Test
      20.times { |i| define_method("test_passes_\#{i}") { assert true } }
      def test_fails = assert_equal(1, 2)
      def test_raises = raise(ArgumentError, "no such shop")
      def test_skips = skip("later")
    end
  RUBY

  def run_tests(text, *options, processes: 3)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "some_test.rb")
      File.write(path, "require \"minitest/autorun\"\n#{text}")
      env = { "SIGFACTORY_TEST_PROCESSES" => processes.to_s }
      Open3.capture2e(env, RbConfig.ruby, File.expand_path("../bin/test", __dir__), path, *options)
    end
  end

  def test_every_test_is_reported_once_as_in_one_process
    [1, 3].each do |processes|
      out, status = run_tests(TESTS, processes:)
      refute status.success?
      assert_includes out, "23 runs, 21 assertions, 1 failures, 1 errors, 1 skips"
      assert_includes out, "no such shop"
    end
  end

  def test_the_options_of_minitest_stand
    out, status = run_tests(TESTS, "--include", "/passes_1/")
    assert status.success?, out
    assert_includes out, "11 runs, 11 assertions, 0 failures, 0 errors, 0 skips"
  end

  def test_a_run_whose_process_died_fails_and_names_the_test
    out, status = run_tests(<<~RUBY)
      class SomeTest < Minitest::Test
        10.times { |i| define_method("test_passes_\#{i}") { assert true } }
        def test_dies = exit!(0)
      end
    RUBY
    refute status.success?
    assert_includes out, "No result from SomeTest#test_dies"
  end

  # CI's machines run a part each, and none may be left out or run twice.
  def test_the_parts_cover_every_test_once
    names = (1..50).map { "SomeTest#test_#{_1}" }
    known = Spread.known
    Spread.known = { "SomeTest#test_3" => 90.0, "SomeTest#test_7" => 40.0, "SomeTest#test_9" => 40.0 }
    mine = (0..2).map { names - Spread.deal(names.shuffle, _1, 3).to_a }
    assert_equal names.sort, mine.flatten.sort
    assert_equal 1, mine.count { _1.include?("SomeTest#test_3") }
    refute_includes mine.find { _1.include?("SomeTest#test_3") }, "SomeTest#test_7"
  ensure
    Spread.known = known
  end
end
