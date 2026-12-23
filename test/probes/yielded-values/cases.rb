# frozen_string_literal: true

# An enumerator such as `each_with_index` yields two values, and a block with
# one parameter takes the first. The signature can say only that the element
# is a pair, so the checker types the parameter `[String, Integer]`. Where the
# block gives nothing back, `a[1]` tells the two apart: a letter of the word,
# or the index.
PAIRS_READ = {
  "map" => "%w[a].each_with_index.map { |a| a }.first",
  "map, _1" => "%w[a].each_with_index.map { _1 }.first",
  "map, an optional parameter" => "%w[a].each_with_index.map { |a = 1| a }.first",
  "map, with a block local" => "%w[a].each_with_index.map { |a; b| a }.first",
  "map, a block made elsewhere" => "%w[a].each_with_index.map(&proc { |a| a }).first",
  "collect" => "%w[a].each_with_index.collect { |a| a }.first",
  "filter_map" => "%w[a].each_with_index.filter_map { |a| a }.first",
  "flat_map" => "%w[a].each_with_index.flat_map { |a| [[a]] }.first",
  "to_h" => "%w[a].each_with_index.to_h { |a| [a, 1] }.keys.first",
  "to_h, the value" => "%w[a].each_with_index.to_h { |a| [1, a] }[1]",
  "with_index of map" => "%w[a].map.with_index { |a| a }.first",
  "each.with_index" => "%w[a].each.with_index(1).map { |a| a }.first",
  "with_index twice" => "%w[a].each_with_index.with_index.map { |a| a }.first",
  "each_with_object" => "%w[a].each_with_object(1).map { |a| a }.first",
  "with_object" => "%w[a].each.with_object(1).map { |a| a }.first",
  "a Hash" => "{ a: 1 }.each_with_index.map { |a| a }.first",
  "a Set" => "Set[1].each_with_index.map { |a| a }.first",
  "a Range" => "(1..2).each_with_index.map { |a| a }.first",
  "lazy" => "%w[a].each_with_index.lazy.map { |a| a }.first",
  "each_entry" => "%w[a].each_with_index.each_entry.map { |a| a }.first",
  "each_entry, a block" => "%w[ab].each_with_index.each_entry { |a| @x = a[1] }\n    @x",
  "each" => "%w[ab].each_with_index.each { |a| @x = a[1] }\n    @x",
  "cycle" => "%w[ab].each_with_index.cycle(1) { |a| @x = a[1] }\n    @x",
  "a local" => "pairs = %w[a].each_with_index\n    pairs.map { |a| a }.first",
  "a parameter" => "%w[a].each_with_index.then { |pairs| pairs.map { |a| a }.first }",
  "a write in the block" => "%w[ab].each_with_index.map { |a| @x = a[1] }\n    @x",
  "find_index" => "%w[ab].each_with_index.find_index { |a| @x = a[1] }\n    @x",
  "take_while" => "%w[ab].each_with_index.take_while { |a| @x = a[1] }\n    @x",
  "drop_while" => "%w[ab].each_with_index.drop_while { |a| @x = a[1] }\n    @x",
  "sum" => "%w[ab].each_with_index.sum { |a| @x = a[1]; 1 }\n    @x",
  "each_slice" => "%w[a].each_with_index.each_slice(1).first",
  "zip" => "%w[a].each_with_index.zip([1]).first",
  "tally" => "%w[a].each_with_index.tally.keys.first",
  "next" => "%w[a].each_with_index.next",
  "to_set" => "%w[a].each_with_index.to_set { |a| a }.first",
  "uniq" => "%w[ab].each_with_index.uniq { |a| @x = a[1] }\n    @x",
  "sort_by" => "%w[ab].each_with_index.sort_by { |a| @x = a[1]; 1 }\n    @x",
  "min_by" => "%w[ab].each_with_index.min_by { |a| @x = a[1]; 1 }\n    @x",
  "min" => "%w[ab cd].each_with_index.min { |a, b| @x = a[1]; 1 }\n    @x",
  "minmax_by" => "%w[ab].each_with_index.minmax_by { |a| @x = a[1]; 1 }\n    @x",
  "each_with_object of pairs" => "%w[ab].each_with_index.each_with_object(1) { |a, _| @x = a[1] }\n    @x",
  "each_with_index of pairs" => "%w[ab].each_with_index.each_with_index { |a, _| @x = a[1] }\n    @x",
  "with_index of pairs" => "%w[ab].each_with_index.with_index { |a, _| @x = a[1] }\n    @x",
  "chunk_while" => "%w[ab cd].each_with_index.chunk_while { |a, _| @x = a[1] }.to_a\n    @x",
  "slice_when" => "%w[ab cd].each_with_index.slice_when { |a, _| @x = a[1] }.to_a\n    @x",
  "chunk" => "%w[ab].each_with_index.chunk { |a| @x = a[1]; 1 }.to_a\n    @x",
  "partition" => "%w[ab].each_with_index.partition { |a| @x = a[1] }\n    @x",
  "group_by" => "%w[ab].each_with_index.group_by { |a| @x = a[1] }\n    @x",
  "find" => "%w[ab].each_with_index.find { |a| @x = a[1] }\n    @x",
  "detect" => "%w[ab].each_with_index.detect { |a| @x = a[1] }\n    @x",
  "select" => "%w[ab].each_with_index.select { |a| @x = a[1] }\n    @x",
  "reject" => "%w[ab].each_with_index.reject { |a| @x = a[1] }\n    @x",
  "reverse_each" => "%w[ab].each_with_index.reverse_each { |a| @x = a[1] }\n    @x",
  "one?" => "%w[ab].each_with_index.one? { |a| @x = a[1] }\n    @x",
  "count" => "%w[ab].each_with_index.count { |a| @x = a[1] }\n    @x",
  "for" => "for a in %w[ab].each_with_index do @x = a[1] end\n    @x",
  "each_pair of a Hash" => "{ a: 1 }.each_pair.map { |a| @x = a[1] }\n    @x",
  "a Hash's each with a block" => "{ a: 1 }.each { |a| @x = a[1] }\n    @x",
  "a Hash's any?" => "{ a: 1 }.any? { |a| @x = a[1] }\n    @x",
  "both named" => "%w[a].each_with_index.map { |a, i| [a, i] }.first",
  "the first named" => "%w[a].each_with_index.map { |a,| a }.first",
  "a splat" => "%w[a].each_with_index.map { |*a| a }.first"
}.freeze

CASES = PAIRS_READ.map do |name, body|
  ["the first of two values: #{name}", <<~RUBY, "Q.new.get", "Q#get"]
    class Q
      def get
        #{body}
      end
    end
  RUBY
end + [
  ["the first of two values: in an instance variable", <<~RUBY, "Q.new.tap(&:run).word", "Q#word"],
    class Q
      attr_reader :word

      def run = %w[ab].each_with_index.each { |a| @word = a[1] }
    end
  RUBY
  ["the first of two values: in an argument", <<~RUBY, "Q.new.get", "Q#keep"]
    class Q
      def get = %w[ab].each_with_index.map { |a| keep(a[1]) }.first

      private

      def keep(word) = word || nil
    end
  RUBY
]
CASES.freeze
