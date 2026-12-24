# frozen_string_literal: true

require "test_helper"

# What a local holds once a `rescue` runs. Each def of RUNS runs in Ruby, and
# each of REFUSED may meet a nil there or stands for a mistake.
class RescuedLocalsTest < Minitest::Test
  RUNS = [
    "tries ||= 0\n raise \"no\" if tries < 2\n tries\nrescue RuntimeError\n tries += 1\n retry if tries < 3\n tries",
    "tries ||= 0\n raise \"no\" if tries < 2\n tries\nrescue RuntimeError\n retry if (tries += 1) < 3\n tries",
    "seen = \"a\"\n words = []\n raise \"no\"\nrescue RuntimeError\n words << seen.upcase\n words.size + 1",
    "begin\n  total = 1\n  total += Integer(\"a\")\n rescue ArgumentError\n  total + 1\n end",
    "total = 1\n Integer(\"1\")\nensure\n puts total + 1 if total < 1",
    "Hash.new { |names, id| names[id] = id.to_s.upcase }[:a]",
    "[\"a\"].pack(\"m\").unpack1(\"H*\").size"
  ].freeze

  REFUSED = [
    "tries ||= Integer(\"1\")\n pay\nrescue RuntimeError\n tries += 1",
    "pay\n tries ||= 0\n pay\nrescue RuntimeError\n tries += 1",
    "tries ||= 0\n pay\n tries = nil\n pay\nrescue RuntimeError\n tries += 1",
    "tries ||= 0\n pay\nrescue RuntimeError\n tries.upcase",
    "\"a\".unpack1(\"C\").upcase", "\"a\".unpack1(\"H*\").upcaes"
  ].freeze

  def test_the_first_lines_of_a_body_run_before_its_rescue
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = (RUNS + REFUSED).each_with_index.map { |body, at| "def m#{at}\n #{body}\nend\n" }
      starts = defs.each_with_object([2]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{defs.join}def pay = raise(\"no\")\nend\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      found = out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
      assert_equal (RUNS.size...defs.size).to_a, found, out
    end
  end

  def test_each_def_that_is_let_through_runs
    RUNS.each { |body| Class.new { class_eval "def m\n #{body}\nend\nself", __FILE__, __LINE__ }.new.m }
  end
end
