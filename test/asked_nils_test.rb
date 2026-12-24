# frozen_string_literal: true

require "test_helper"

# What a test for nil in other words says of a value. Each def of RUNS runs
# in Ruby, and each of REFUSED raises there or stands for a mistake.
class AskedNilsTest < Minitest::Test
  READS = "a = ENV[\"SHOP_A\"]\n  b = ENV[\"SHOP_B\"]\n  "

  WORD = /[a-z]\w{0,5}/ #: Regexp

  RUNS = [
    "a.to_s.empty? ? 1 : a.upcase", "return if a.to_s.strip.empty?\n  a.upcase", "return 1 if a.to_s == \"\"\n  a.upcase", "a.upcase unless a.to_s.strip == \"\" || b",
    "return if [a, b].any?(&:nil?)\n  a + b", "a + b if [a, b].none?(&:nil?)", "a + b if [a, b].all?",
    "return unless a.to_s.match?(/\\A\\w+\\z/)\n  a.upcase", "a.to_s.strip =~ /e|d/ ? a.upcase : 1", "return unless /\\A\#{WORD}\\z/o.match?(a.to_s)\n  a.upcase", "/r/ === a.to_s && a.upcase", "a.upcase if WORD.match(a.to_s)"
  ].freeze

  REFUSED = [
    "a.to_s.empty? ? 1 : a.upcaes", "a.upcase if a.to_s.empty?", "a.upcase unless a.to_s == \"red\"", "return if a.to_s.empty?\n  b.upcase", "a + b if [a, b].any?",
    "return if [a, b].all?(&:nil?)\n  a + b", "return unless [a, b].any?(&:nil?)\n  a + b", "a.upcase unless a.to_s.empty? && b",
    "a.upcase if a.to_s.match?(/\\A\\w*\\z/)", "a.upcase unless a.to_s.match?(/r/)", "a.upcaes if a.to_s.match?(/r/)", "a.upcase if a.to_s.match?(/r|/)", "a.upcase if a.to_s.match?(/\#{b}/)", "b.upcase if a.to_s.match?(/r/)",
    "a.upcase if a.to_s.match?(/\#{WORD}?/)", "a.upcase if a.to_s.match?(MANY)", "a.upcase if a.to_s.match?(/ (?# r) /x)"
  ].freeze

  def test_a_test_in_other_words_rules_the_nil_out
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = (RUNS + REFUSED).each_with_index.map { |body, at| "def m#{at}\n  #{READS}#{body}\nend\n" }
      starts = defs.each_with_object([4]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n  WORD = /[a-z]\\w{0,5}/\n  MANY = /\\w*/\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      found = out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
      assert_equal (RUNS.size...defs.size).to_a, found, out
    end
  end

  def test_each_def_that_is_let_through_runs
    one = Class.new { const_set(:WORD, WORD); RUNS.each_with_index { |body, at| class_eval "def m#{at}\n  #{READS}#{body}\nend", __FILE__, __LINE__ } }.new
    [nil, "", " ", "red"].repeated_permutation(2) do |a, b|
      ENV.update("SHOP_A" => a, "SHOP_B" => b)
      RUNS.each_index { one.public_send(:"m#{_1}") }
    end
  ensure
    ENV.update("SHOP_A" => nil, "SHOP_B" => nil)
  end
end
