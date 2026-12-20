# frozen_string_literal: true

require "minitest/autorun"
require_relative "finding_gaps"

class FindingGapsTest < Minitest::Test
  def test_independent_barriers_and_scanner_agreement
    rows = FindingGaps.analyze(<<~CODE, "item.rb")
      class Item
        def first; render(title); end
        def second; render(title) if ready; end
        def third(key); object.render(title); end
        def fourth; warmup; render(title); end
        def fifth; render(title, author); end
        def sixth; name = :ok; render(name, title); end
        def seventh; label = caption; render(label, title); end
        def caption; @caption; end
        def self.build; render(title); end
      end
    CODE
    stats = FindingGaps.summary(rows)
    assert_equal 9, stats[:positions]
    assert_equal 8, stats[:in_scope]
    assert_equal 4, stats[:scanner_sites]
    assert_equal({ "context" => 1, "prior_statement" => 1, "earlier_bare" => 1 }, stats[:sole])
    assert_equal 1, stats[:multiple]
    assert_equal "call:warmup", rows[3][:barriers]["prior_statement"]
    assert_equal %w[parameters receiver], rows[2][:barriers].keys
    assert_equal stats[:in_scope], stats[:first].values.sum + stats[:scanner_sites]
  end

  def test_receiver_screen
    calls = FindingGaps.receivers(<<~CODE, "item.rb")
      class Item
        belongs_to :shop
        def name; shop.name; end
        def safe; shop&.name; end
        def later; shop.name; work; end
        def other; author.name; end
        def args; shop.fetch(id); end
      end
    CODE
    assert_equal ["Item#name"], calls.select { _1[:simple] && _1[:belongs_to] }.map { _1[:key] }
    assert_equal 5, calls.size
  end

  def test_invalid_or_missing_input_does_not_report_zero
    assert_raises(RuntimeError) { FindingGaps.analyze("def broken(", "invalid.rb") }
    assert_raises(RuntimeError) { FindingGaps.report(File.join(__dir__, "not_an_app")) }
  end
end
