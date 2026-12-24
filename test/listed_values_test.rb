# frozen_string_literal: true

require "test_helper"

# What is picked from a set, from both ends of a list, and from the walk of
# one with its places, where the list holds something. A line marked wrong can
# meet a nil, or names a method that nothing answers; each other one cannot.
class ListedValuesTest < Minitest::Test
  BAG = <<~'RUBY'
    class Bag
      SHADES = Set["red", "blue"].freeze
      OPEN = Set["red", "blue"]
      def shade = SHADES.first.upcase
      def open_shade = OPEN.first.upcase # wrong
      def number = Set[2, 1].max + [3, 1].minmax.first
      def none(text) = Set[*"#{text}".split(",")].max.upcase # wrong

      def read(text)
        words = Set.new("#{text}".split(","))
        return if words.empty?
        words.first.upcase + words.min.upcase + words.max_by(&:size).upcase + words.sort.last.upcase
      end

      def emptied(text)
        words = Set.new("#{text}".split(","))
        return if words.empty?
        words.delete("a")
        words.first.upcase # wrong
      end

      def handed(text)
        words = Set.new("#{text}".split(","))
        return if words.empty?
        cut(words)
        words.first.upcase # wrong
      end
      def cut(words) = words.clear

      def spelled(text)
        words = Set.new("#{text}".split(","))
        words.first.upcsae if words.any? # wrong
      end

      def untested(text)
        words = Set.new("#{text}".split(","))
        words.min.upcase # wrong
      end

      def ends(text)
        words = "#{text}".split(",")
        return if words.empty?
        low, high = words.map(&:size).minmax
        low + high + words.minmax_by(&:size).last.size
      end

      def loose_ends(text)
        low, high = "#{text}".split(",").minmax
        low.upcase # wrong
      end

      def spelled_ends(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.minmax.first.upcsae # wrong
      end

      def left(text)
        words = "#{text}".split(",")
        return if words.empty?
        low, high = words.minmax_by { |word| break [nil, nil] if word == "a"; word.size }
        low.upcase # wrong
      end

      def emptied_ends(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.clear
        words.minmax.last.upcase # wrong
      end

      def longest(text)
        words = "#{text}".split(",")
        return if words.empty?
        word, at = words.each_with_index.max_by { |word, _| word.size }
        word.upcase * at
      end

      def loose_longest(text)
        words = "#{text}".split(",")
        word, at = words.each_with_index.max_by { |word, _| word.size }
        word.upcase # wrong
      end

      def shorter(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.shift
        word, at = words.each_with_index.max_by { |word, _| word.size }
        word.upcase # wrong
      end

      def spelled_longest(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.each_with_index.max_by { |word, _| word.size }.first.upcsae # wrong
      end

      def walked(text)
        words = "#{text}".split(",")
        return if words.empty?
        walk = words.each_with_index
        words.clear
        walk.max_by { |word, _| word.size }.last.upcase # wrong
      end

      def pick(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.each_with_index.select { |word, _| word.size > 9 }.max_by { |word, _| word.size }.first.upcase # wrong
      end

      def taken(text)
        words = "#{text}".split(",")
        return if words.empty?
        first, second = words.max(2)
        second.upcase # wrong
      end

      def caller_name = caller_locations(1, 1).first.path.upcase
      def caller_label = caller_locations(1, 1).first.label.upcase # wrong
      def caller_real = caller_locations(1, 1).first.absolute_path.upcase # wrong
      def caller_spelled = caller_locations(1, 1).first.path.upcsae # wrong
    end
  RUBY

  def test_what_a_filled_list_gives_is_there
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "bags.gemspec" => "Gem::Specification.new { |s| s.name = %(bags) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "sig/bag.rbs" => "class Bag\n  SHADES: Set[String]\n  OPEN: Set[String]\nend\n",
        "lib/bag.rb" => BAG }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      lines = BAG.lines
      assert_equal lines.each_index.select { lines[_1].end_with?("# wrong\n") }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/bag\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
    end
  end
end
