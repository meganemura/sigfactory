# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Methods of Ruby whose signature in RBS leaves out something that Ruby gives.
SOURCE = <<~RUBY
  class Box
    def inject_none = [1].drop(1).inject { |a, b| a + b }
    def reduce_none = [1].drop(1).reduce { |a, b| a + b }
    def inject_range = (1..0).inject { |a, b| a + b }
    def inject_hash = { a: 1 }.reject { true }.inject { |a, _| a }
    def inject_block(&block) = [1].drop(1).inject(&block)
    def inject_local
      found = [1].drop(1).inject { |a, b| a + b }
      found
    end
    def inject_kept = @kept ||= [1].drop(1).inject { |a, b| a + b }
    def inject_written
      @sum = [1].drop(1).inject { |a, b| a + b }
      @sum
    end
    def inject_inside = [[1].drop(1)].map { |list| list.inject { |a, b| a + b } }.first
    def inject_handed = same([1].drop(1).inject { |a, b| a + b })
    def inject_start = [1].drop(1).inject(0) { |a, b| a + b }
    def casecmp = "a".casecmp("\\u00e4".encode("UTF-16LE"))
    def casecmp_ask = "a".casecmp?("\\u00e4".encode("UTF-16LE"))
    def below = String < Integer
    def below_or_same = String <= Integer
    def above = String > Integer
    def above_or_same = String >= Integer
    def below_local
      found = String < Integer
      found
    end
    def lazy_map = [1].lazy.map { |n| n + 1 }
    def lazy_select = [1].lazy.select { |n| n > 1 }
    def lazy_reject = [1].lazy.reject { |n| n > 1 }
    def lazy_flat_map = [1].lazy.flat_map { |n| [n] }
    def lazy_filter_map = [1].lazy.filter_map { |n| n }
    def lazy_uniq = [1].lazy.uniq
    def lazy_first = [1].lazy.first(1)
    def lazy_take = [1].lazy.take(1)
    def lazy_drop = [1].lazy.drop(1)
    def lazy_zip = [1].lazy.zip([2])
    def lazy_grep = [1].lazy.grep(Integer)
    def lazy_grep_v = [1].lazy.grep_v(Integer)
    def lazy_with_index = [1].lazy.with_index { |n, _| n }
    def lazy_forced = [1].lazy.map { |n| n + 1 }.to_a
    def lazy_sorted = [2, 1].lazy.sort
    def lazy_names = [[1].lazy].map(&:uniq).first
    def lazy_either(some = true) = (some ? [1].lazy : [1]).map { |n| n }
    def each_index = [1, 2].each.each_with_index { |n, _| n }
    def each_index_of_lazy = [1, 2].lazy.each_with_index { |n, _| n }
    def each_index_of_list = [1, 2].each_with_index { |n, _| n }
    def lazy_names_local
      lists = [[1].lazy]
      lists.map(&:uniq).first
    end
    def enumerator = [1, 2].each.to_enum
    def enumerator_each = [1, 2].each.to_enum.each { |n| n }
    def counted = [1, 2].each_with_index.map { |n, index| n + index }

    private

    def same(value) = value
  end
RUBY
BELOW = <<~RUBY
  class Rows < Enumerator::Lazy
    def names = map { |n| n.to_s }
    def list = self.select { |n| n }
  end
RUBY

CASES = %w[
  inject_none reduce_none inject_range inject_hash inject_local inject_kept inject_written inject_inside inject_handed inject_start casecmp casecmp_ask
  below below_or_same above above_or_same below_local lazy_map lazy_select lazy_reject lazy_flat_map lazy_filter_map lazy_uniq lazy_first lazy_take
  lazy_drop lazy_zip lazy_grep lazy_grep_v lazy_with_index lazy_forced lazy_sorted lazy_names lazy_names_local lazy_either each_index each_index_of_lazy each_index_of_list
  enumerator enumerator_each counted
].map { |name| [name, SOURCE, "Box.new.#{name}", "Box##{name}"] } + [
  ["inject with a block handed on", SOURCE, "Box.new.inject_block { |a, b| a + b }", "Box#inject_block"],
  ["a class below Lazy, by self", BELOW, "Rows.new([1]) { |y, n| y << n }.names", "Rows#names"],
  ["a class below Lazy, by self written", BELOW, "Rows.new([1]) { |y, n| y << n }.list", "Rows#list"]
] + {
  "Array of an order or nil" => "[Order.new].find { |order| order.nil? }",
  "Array of an order or a list" => "rand > 2 ? Order.new : [Order.new, Order.new]",
  "Array of an order or a pair" => "rand > 2 ? Order.new : { a: 1, b: 2 }",
  "Array of an object below that has a to_a" => "[Pair.new, Order.new].first",
  "Array of an object of a class with a to_a" => "Pair.new",
  "Array of a text" => "\"a\"",
  "Array of a list" => "[Order.new]",
  "Array of a list or nil" => "[[1, 2]].find { |list| list.nil? }"
}.map do |name, value|
  [name, <<~RUBY, "Shelf.new.get", "Shelf#get"]
    class Order
    end
    class Pair < Order
      def to_a = [1, 2]
    end
    class Shelf
      def value = #{value}
      def get = Array(value)
      def kept
        found = Array(value)
        found
      end
    end
  RUBY
end
