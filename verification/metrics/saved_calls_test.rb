# frozen_string_literal: true

require "minitest/autorun"
require_relative "saved_calls"

class SavedCallsTest < Minitest::Test
  def command(text, code)
    script = <<~'RUBY'
      output = ARGV.find { _1.start_with?("--output=") }.delete_prefix("--output=")
      File.write(output, ARGV[0])
      exit Integer(ARGV[1])
    RUBY
    [RbConfig.ruby, "-e", script, "--", text, code.to_s]
  end

  def test_a_retry_only_reuses_a_readable_result_from_a_completed_check
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "calls.json")
      text = '{"files":[]}'
      capture_io do
        assert_raises(SystemExit) { SavedCalls.read(dir, dir) { command(text, 2) } }
      end
      refute File.exist?(saved)

      assert_raises(JSON::ParserError) { SavedCalls.read(dir, dir) { command('{"files":', 0) } }
      refute File.exist?(saved)

      assert_equal({ "files" => [] }, SavedCalls.read(dir, dir) { command(text, 1) })
      assert_equal text, File.read(saved)
      assert_equal({ "files" => [] }, SavedCalls.read(dir, dir) { flunk "collected twice" })
    end
  end
end
