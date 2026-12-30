# frozen_string_literal: true

require "test_helper"

# What a list holds once a block has picked its elements. Each line of RUNS
# runs in Ruby, and each of REFUSED raises there or stands for a mistake.
class FilteredListsTest < Minitest::Test
  RUNS = <<~'RUBY'
    ["red", nil].reject(&:nil?).map(&:upcase)
    ["red", nil].select(&:itself).map(&:upcase)
    ["red", nil].reject { |word| word.nil? || word.empty? }.map { |word| word.upcase }
    ["red", nil].select { |word| word }.map(&:upcase)
    ["red", nil].filter { |word| !word.nil? }.map(&:upcase)
    ["red", nil].select { |word| word&.start_with?("r") }.map(&:upcase)
    ["red", 3].select { |one| one.is_a?(String) }.map(&:upcase)
    ["red", 3].select { |one| one.is_a?(String) && one.size > 1 }.map(&:upcase)
    ["red", 3].reject { |one| one.is_a?(Integer) }.map { |one| one.upcase }
    ["red", 3].select { String === _1 }.map(&:upcase)
    ["red", 3].find { |one| one.is_a?(String) }&.upcase
    ["red", 3].grep(String).map(&:upcase)
    [["red", nil], [3]].map { |list| list.select { |one| one.is_a?(String) }.map(&:upcase) }
    ["red", 3].select { |one| ["red", 3].select { |other| other.is_a?(String) }.any? { |other| other.upcase == one } }.size
    { a: "red", b: nil }.reject { |_, word| word.nil? }.map { |_, word| word.upcase }
    { a: "red", b: nil }.select { |_, word| word }.transform_values(&:upcase)
  RUBY

  REFUSED = <<~'RUBY'
    ["red", nil].reject(&:nil?).map(&:upcaes)
    ["red", nil].select(&:nil?).map(&:upcase)
    ["red", nil].reject { |word| word.nil? && rand > 1 }.map(&:upcase)
    ["red", nil].select { |word| word || rand < 1 }.map(&:upcase)
    ["red", 3].select { |one| one.is_a?(String) }.map(&:upcaes)
    ["red", 3].select { |one| one.is_a?(Integer) }.map(&:upcase)
    ["red", 3].reject { |one| one.is_a?(String) }.map(&:upcase)
    ["red", 3].select { |one| one.is_a?(String) || one.is_a?(Integer) }.map(&:upcase)
    ["red", 3].select { |one| one.upcase }
    ["red", 3].find { |one| one.is_a?(String) }.upcase
    ["red", 3].grep(Integer).map(&:upcase)
    { a: "red", b: nil }.reject { |pair| pair.nil? }.map { |_, word| word.upcase }
    { a: "red", b: nil }.reject { |key, _| key.nil? }.map { |_, word| word.upcase }
  RUBY

  def refused(lines)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      [out.lines.grep(%r{\Alib/labels\.rb}).map { _1[/:(\d+):/, 1].to_i }, out]
    end
  end

  def test_the_test_of_the_block_says_what_the_elements_are
    lines = (RUNS + REFUSED).lines(chomp: true)
    found, out = refused(lines)
    assert_equal lines[RUNS.lines.size..], found.map { lines[_1 - 2] }.uniq, out
  end

  # No line and no name moves where the block stands on lines of its own.
  def test_a_block_on_lines_of_its_own
    found, out = refused(["[\"red\", 3]\n    .select do |one|\n      # A word.\n      one.is_a?(String)\n    end\n    .map { |one| one.upcase + one.upcaes }"])
    assert_equal [7], found, out
  end

  def test_each_line_that_is_let_through_runs
    RUNS.each_line { |line| eval(line) } # rubocop:disable Security/Eval, Style/EvalWithLocation
  end

  # Another pass may have written a line of the file anew, so what stands
  # behind it has moved.
  def test_places_move_with_the_lines_in_front_of_them
    lists = Sigfactory::FilteredLists
    text = "# é\nship(size)\ntext.upcase\n"
    place = [3, 0, 4, 16, 20, "@text", 0]
    assert_equal "text", text.byteslice(16...20)
    assert_equal [place], lists.moved([place], text, text)
    anew = "# é\nship((size.to_s))\ntext.upcase\n"
    (_, _, _, from, to, put), = lists.moved([place], text, anew)
    assert_equal ["text", "@text"], [anew.byteslice(from...to), put]
    assert_equal [], lists.moved([place], text, "# é\nship(size)\n(text).upcase\n")
  end
end
