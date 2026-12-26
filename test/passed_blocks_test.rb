# frozen_string_literal: true

require "test_helper"

# A block handed on where there may be none. Each def of RUNS runs in Ruby
# with a block and without one, and each of REFUSED raises there or stands
# for a mistake.
class PassedBlocksTest < Minitest::Test
  RUNS = [
    "(&block) = File.open(__FILE__, &block)", "(&) = File.open(__FILE__, &)", "(&block) = File.open(__FILE__, \"r\", &block).to_s",
    "(&block) = { \"é\" => 1 }.fetch(\"é\", &block)", "(&block) = \"é\".then(&block)", "(&)\n  File.foreach(__FILE__, chomp: true, &)\n  nil\nend",
    "(&block)\n  up = :to_s.to_proc >> :upcase.to_proc\n  [\"a\"].map(&up)\nend", "(&block)\n  up = Proc.new { |x| x } if block\n  [\"a\"].map(&up)\nend"
  ].freeze

  REFUSED = [
    "(&block) = 3.tap(&block)", "(&) = 3.tap(&)", "(&block) = File.opne(__FILE__, &block)", "(&block) = [\"a\"].map(&:upcaes)", "(&block) = [\"a\"].map(&1)",
    "(&block)\n  up = Proc.new { |x| x }\n  [\"a\"].map(&up).upcaes\nend"
  ].freeze

  def test_a_call_that_takes_a_block_or_none_takes_one_that_may_be_missing
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = (RUNS + REFUSED).each_with_index.map { |rest, at| "def m#{at}#{rest}\n" }
      starts = defs.each_with_object([2]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      found = out.lines.grep(%r{\Alib/labels\.rb:\d}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
      assert_equal (RUNS.size...defs.size).to_a, found, out
    end
  end

  def test_each_def_that_is_let_through_runs
    one = Class.new { RUNS.each_with_index { |rest, at| class_eval "def m#{at}#{rest}", __FILE__, __LINE__ } }.new
    RUNS.each_index do |at|
      one.public_send(:"m#{at}")
      one.public_send(:"m#{at}", &:to_s)
    end
  end
end
