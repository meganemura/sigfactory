# frozen_string_literal: true

require "test_helper"

# What `scan` and `each_cons` give for the literal they are called with, and
# what an OpenStruct answers. Each line of RUNS runs in Ruby, and each of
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
    OpenStruct.new(name: "red").name.upcase
    OpenStruct.new(name: "red").tap { |label| label.size = 2 }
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
    OpenStruct.new(name: "red").name("blue")
    OpenStruct.new(name: "red").naem
  RUBY

  def test_the_literal_says_what_the_elements_are
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      lines = (RUNS + REFUSED).lines(chomp: true)
      Probe.write(dir, "app/services/labels.rb", "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      Shop.sigfactory(dir, "rbs")
      out = Shop.sigfactory(dir, "check", "--no-baseline")[1]
      refused = out.lines.grep(%r{\Aapp/services/labels\.rb}).map { _1[/:(\d+):/, 1].to_i - 2 }.uniq
      assert_equal (RUNS.lines.size...lines.size).to_a, refused, out
    end
  end

  def test_each_line_that_is_let_through_runs
    # OpenStruct is no part of a plain Ruby 4.0.
    RUNS.lines.grep_v(/OpenStruct/).each { |line| eval(line) } # rubocop:disable Security/Eval, Style/EvalWithLocation
  end
end
