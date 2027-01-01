# frozen_string_literal: true

require "test_helper"
require "open3"
require "securerandom"

# What the literal a method of Ruby is called with says of the elements it
# gives. Each line of RUNS runs in Ruby, and each of
# REFUSED raises there or stands for a mistake.
class LiteralShapesTest < Minitest::Test
  RUNS = <<~'RUBY'
    "3 red, 12 blue".scan(/\d+/).map(&:to_i).max
    "red blue".scan(/\w+/).each { |word| word.upcase }
    "red blue".scan(/\w+/) { |word| word.upcase }
    "red red".scan("red").map(&:upcase)
    "red=3".scan(/(\w)=/).flatten.map(&:upcase)
    "red=3".scan(/(\w)=/).map { |found| found[0].upcase }
    "red=3".scan(/(\w+)=(\w+)/).map { |key, value| key.upcase + value.upcase }
    "red=3".scan(/(\w+)=(\w+)/) { |key, value| key.upcase + value.upcase }
    [3, 5, 9].each_cons(2).map { |before, after| after - before }
    [3, 5, 9].each_cons(2) { |before, after| after - before }
    [3, 5, 9].combination(2).map { |one, other| one * other }
    [3, 5, 9].permutation(2) { |one, other| one * other }
    [3, 5, 9].each_slice(2).map { |left, right| left + (right || 0) }
    (0..60).step(15).map { |minute| minute * 60 }
    0.step(60, 15) { |minute| minute * 60 }
    CSV.parse("name,size\nred,3", headers: true).map { |row| row["name"] }
    CSV.parse("name,size\nred,3", headers: true, header_converters: :symbol).each { |row| row[:name] }
    CSV.parse("name,size\nred,3", headers: true) { |row| row["name"] }
    CSV.parse("name,size\nred,3").map { |row| row.first.to_s }
    CSV.parse("name;size\nred;3", col_sep: ";").size
    SecureRandom.random_bytes(4).unpack1("N").succ
    (byte = Random.bytes(1)) && byte.unpack1("C").succ
  RUBY

  REFUSED = <<~'RUBY'
    "red blue".scan(/\w+/).upcase
    "red blue".scan(/\w+/).map(&:upcaes)
    "red blue".scan(/\w+/).map { |word| word.upcaes }
    "red=3".scan(/(\w+)=(\w+)?/).map { |key, value| value.upcase }
    "red=3".scan(/(\w+)=|(\w+)/).map { |key, value| key.upcase }
    "red=3".scan(/(\w+)=(\w+)/).map { |key, value| value.upcaes }
    [3, 5, 9].each_cons(2).map { |before, after| after.succc }
    [3, 5, 9].each_cons(2).map { |before, after, last| last - before }
    [3, 5, 9].each_slice(2).map { |before, after| after - before }
    [3, 5, 9].combination(2).map { |one, other| other.succc }
    (0..60).step(15).map { |minute| minute.succc }
    (0..60).step(7.5).map { |minute| minute.succ }
    CSV.parse("name,size\nred,3", headers: true).map { |row| row.fecth("name") }
    CSV.parse("name,size\nred,3").map { |row| row["name"] }
    CSV.parse("name,size\nred,3").mpa(&:first)
    SecureRandom.random_bytes(3).unpack1("N").succ
    SecureRandom.random_bytes(4).unpack1("N").succc
    (byte = Random.bytes(1)) && byte.clear && byte.unpack1("C").succ
    (byte = Random.bytes(rand(2))) && byte.unpack1("C").succ
  RUBY

  def test_the_literal_says_what_the_elements_are
    lines = (RUNS + REFUSED).lines(chomp: true)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\nrequire \"csv\"\nrequire \"securerandom\"\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refused = out.lines.grep(%r{\Alib/labels\.rb}).map { _1[/:(\d+):/, 1].to_i - 2 }.uniq
      assert_equal (RUNS.lines.size...lines.size).to_a, refused, out
    end
  end

  def test_each_line_that_is_let_through_runs
    # CSV is no part of a plain Ruby 4.0.
    RUNS.lines.grep_v(/CSV/).each { |line| eval(line) } # rubocop:disable Security/Eval, Style/EvalWithLocation
  end

  # Each text with a method of its own in front of Ruby's. The last line
  # raises, and the line of the literal said that it gives a String.
  REPLACED = {
    "def on the object" => "text = +\"YQ==\"\ndef text.unpack1(format, offset: 0) = 42\ntext.unpack1(\"m\").upcase\n",
    "define_singleton_method" => "text = +\"YQ==\"\ntext.define_singleton_method(:unpack1) { |_| 42 }\ntext.unpack1(\"m\").upcase\n",
    "class << the object" => "text = +\"YQ==\"\nclass << text\n  def unpack1(format, offset: 0) = 42\nend\ntext.unpack1(\"m\").upcase\n",
    "Ruby's own class" => "class String\n  def unpack1(format, offset: 0) = 42\nend\n\"YQ==\".unpack1(\"m\").upcase\n",
    "a module" => "module Coded\n  def unpack1(format, offset: 0) = 42\nend\ntext = +\"YQ==\"\ntext.extend(Coded)\ntext.unpack1(\"m\").upcase\n"
  }.freeze
  KEPT = <<~'RUBY'
    class Reader
      attr_accessor :step
      def unpack1(format) = 42
      def self.scan(pattern) = 42
    end
    module Steps
      def each_cons(count) = 42
      def scan(pattern) = 42
    end
    class Wizard
      include Steps
      alias scan each_cons
    end
    def reader
      text = Reader.new
      def text.scan(pattern) = 42
      text
    end
    text = "red"
    text.scan(/\w+/).map(&:upcase)
    "YQ==".unpack1("m").upcase
    (0..60).step(15).map { |minute| minute * 60 }
    [3, 5, 9].each_cons(2).map { |before, after| after - before }
  RUBY

  def test_a_method_in_front_of_rubys_own_keeps_the_refusal
    REPLACED.each do |name, text|
      assert_match(/NoMethodError/, Open3.capture2e(RbConfig.ruby, "-e", text).first, name)
      assert_includes checked(text), "lib/labels.rb:#{text.lines.size}:", name
    end
  end

  def test_a_method_of_another_class_changes_nothing
    assert_empty checked(KEPT).lines.grep(/\Alib/)
  end

  def checked(text)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "lib/labels.rb" => text }.each { |path, one| Probe.write(root, path, one) }
      Shop.sigfactory(root, "rbs")
      Shop.sigfactory(root, "check", "--no-baseline")[1]
    end
  end
end
