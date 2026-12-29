# frozen_string_literal: true

require "minitest/autorun"
require_relative "setup_report"

class SetupReportTest < Minitest::Test
  def files(kind, messages)
    [{ "path" => "test/shop.rb",
       "calls" => [{ "kind" => kind, "method_name" => "title", "start" => 1, "end" => 2 }],
       "diagnostics" => messages.map { { "code" => "Ruby::NoMethod", "message" => _1 } } }]
  end

  def test_changes_at_one_location
    a = files("no_method", %w[old old])
    b = files("typed", %w[old new])
    result = SetupReport.compare(a, a, b)
    assert_equal ["new"], result[:added].map(&:last)
    assert_equal ["old"], result[:removed].map(&:last)
    assert_equal 1, result[:paired]
    assert_equal "typed", result[:changes].first[:to]
    assert_raises(RuntimeError) { SetupReport.compare(a, b, b) }
    assert_raises(RuntimeError) { SetupReport.compare(a, a, []) }
  end
end
