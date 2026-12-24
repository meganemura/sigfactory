# frozen_string_literal: true

require "test_helper"

# The slices from the start of a string or a list, which are never nil.
class LeadingSlicesTest < Minitest::Test
  def call(text) = Prism.parse(text).value.statements.body.first

  def given?(text, *names) = !Sigfactory::LeadingSlices.edits(call(text)) { names }.empty?

  # What Ruby gives for each slice is the measure.
  def test_a_slice_taken_for_one_from_the_start_is_never_nil
    values = ["", "a", "abcde", [], [1], [1, 2, 3, 4, 5]]
    places = (-6..6).to_a
    slices = places.product(places).flat_map { |from, to| ["[#{from}, #{to}]", "[#{from}..#{to}]", "[#{from}...#{to}]", ".slice(#{from}, #{to})"] }
    slices += places.flat_map { ["[#{_1}]", "[#{_1}..]", "[..#{_1}]", "[...#{_1}]"] }
    taken, left = slices.partition { given?("v#{_1}", "::String#[]") }
    taken.each { |slice| values.each { |value| refute_nil eval("value#{slice}", binding, __FILE__, __LINE__), "#{value.inspect}#{slice}" } }
    left.each { |slice| assert values.any? { |value| eval("value#{slice}", binding, __FILE__, __LINE__).nil? }, slice }
  end

  def test_a_place_that_the_text_does_not_give_stays
    ["v[0, max]", "v[from..max]", "v[from..3]", "v[/a/, 0]", "v[\"a\"]", "v&.slice(0, 2)", "v[0, 2, 3]", "v.first(0)"].each { refute given?(_1, "::String#[]"), _1 }
    assert given?("v[0..max]", "::String#[]")
    [nil, *-9..9].product(["", "abc", [], [1, 2]]).each { |max, value| refute_nil value[0..max] }
  end

  # A length from a local or a constant is enough where it is never below zero.
  def test_check_takes_a_length_that_is_never_below_zero
    good = ["max = given.to_s.to_i\n  max > 0 ? line[0, max].upcase : line", "max = given.to_s.size\n  line[0, max].upcase if max > 0", "line[0, WIDTH].upcase", "line[0, line.size].upcase"]
    bad = ["max = given.to_s.size\n  line[0, max - 9].upcase if max > 0", "max = line.to_i\n  line[0, max].upcase", "max = line.to_i\n  line[0, max].upcase if max < 0", "max = line.to_i\n  if max > 0\n    max -= 5\n    line[0, max].upcase\n  end",
           "line[0, BELOW].upcase", "line[0, WIDTH].upcaes", "line[0, OPEN].upcase"]
    lib = "class Labels\n  WIDTH = 8\n  BELOW = -8\n  OPEN = \"8\".to_i\n"
    assert_equal (good.size...(good.size + bad.size)).to_a, refused(good + bad, lib)
  end

  def test_the_slice_is_a_method_of_a_string_or_a_list
    assert given?("v[0, 2]", "::Array#[]", "::Hash#[]")
    assert given?("v[..2]", "::Array#[]", "::String#[]")
    refute given?("v[..2]", "::Array#[]", "::Hash#[]")
    refute given?("v[0, 2]", "::Array#[]", "::Order#[]")
    refute given?("v[0, 2]", "::Hash#[]")
    refute given?("v[0, 2]")
  end

  def test_check_follows_a_slice_into_locals_and_arguments
    good = ["short = \"\#{line}\"[0, 8]\n  short.upcase", "File.join(\"a\", \"\#{line}\"[0, 2], \"\#{line}\"[..9][0, 3])", "day = \"\#{line}\".slice(0..9)\n  Date.iso8601(day)", "puts \"\#{line}\"[0, 8], 1\n  \"\#{line}\".split(\",\")[0, 2].size"]
    bad = ["short = \"\#{line}\"[1, 8]\n  short.upcase", "short = \"\#{line}\"[0, 8]\n  short.upcsae", "Integer(\"\#{line}\"[0, 8].to_a)", "File.join(\"a\", \"\#{line}\"[0, \"\#{line}\".size - 5])"]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = [*good, *bad].each_with_index.map { |body, at| "def m#{at}(line)\n  #{body}\nend\n" }
      starts = defs.each_with_object([3]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "require \"date\"\nclass Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal [4, 5, 6, 7], out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq, out + err
    end
  end

  private

  # The places of the bodies that a check refuses, each with a String in line.
  def refused(bodies, head)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = bodies.each_with_index.map { |body, at| "def m#{at}(given)\n  line = \"\#{given}\"\n  #{body}\nend\n" }
      starts = defs.each_with_object([head.lines.size + 1]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "#{head}#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
    end
  end
end
