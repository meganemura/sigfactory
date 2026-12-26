# frozen_string_literal: true

require "test_helper"
require "sigfactory/next_values"

# Which defs hold a block or a lambda that can end early with a value the
# checkers do not read, and which lines of them carry a value on.
class NextValuesTest < Minitest::Test
  def scan(text) = Sigfactory::NextValues.scan(text)

  def test_a_next_in_a_block_marks_its_def_and_the_carriers_in_it
    found = scan(<<~RUBY)
      class Q
        def a(c)
          v = [1].map do |x|
            next "s" if c
            x
          end
          @v = v
          take(v)
        end
        def b = [1].map { |x| x }
      end
    RUBY
    assert_equal [2], found.defs.keys
    assert_match(/line 4/, found.defs.fetch(2))
    assert_equal [3, 7, 8], found.lines.sort
  end

  def test_a_bare_next_counts_since_it_gives_nil
    assert_equal [1], scan("def a(c) = [1].map { |x| next if c; x }\n").defs.keys
  end

  def test_a_next_in_a_loop_gives_no_value
    assert_empty scan(<<~RUBY).defs
      def a(items)
        while items.any?
          next if items.shift
        end
        for x in items
          next
        end
      end
    RUBY
  end

  def test_a_next_in_a_loop_inside_a_block_is_the_loops
    assert_empty scan("def a(n) = [1].each { while n; next; end }\n").defs
  end

  def test_a_next_in_the_block_of_a_method_whose_result_ignores_it_counts_for_nothing
    assert_empty scan("def a(c) = [1].each { |x| next 2 if c; x }\n").defs
    assert_empty scan("def a = Story.find_each { |s| next if s.ok?; s.save }\n").defs
    assert_empty scan("task pack: :environment do\n  next unless ready?\n  PackJob.perform_later(1)\nend\n").lines
    assert_empty scan("def a(c) = [1].select { |x| next true if c; x }\n").defs
  end

  def test_multiple_values_can_escape_through_a_method_of_the_same_name
    Sigfactory::NextValues::IGNORED.each do |name|
      ["1, 2", "*[1, 2]"].each do |values|
        assert_equal [1], scan("def get = #{name} { next #{values} unless false; 1 }").defs.keys, name.to_s
      end
      assert_empty scan("def get = #{name} { next [1, 2] unless false; 1 }").defs, name.to_s
    end
    assert_empty scan("def get = (while active?; next 1, 2; end)").defs
  end

  def test_a_bare_next_in_filter_map_is_dropped_but_a_value_is_not
    assert_empty scan("def a(c) = [1].filter_map { |x| next unless c; x }\n").defs
    assert_equal [1], scan("def a(c) = [1].filter_map { |x| next 's' if c; x }\n").defs.keys
    assert_equal [1], scan("def a(c) = [1].each { [2].map { next 2 if c; 1 } }\n").defs.keys
  end

  def test_a_return_leaves_a_lambda_but_a_block_returns_from_the_def
    assert_equal [1, 2, 3], scan(<<~RUBY).defs.keys
      def a(c) = -> { return 1 if c; 2 }
      def b(c) = lambda { return 1 if c; 2 }
      def c(c) = -> { [1].each { return 1 if c }; 2 }
      def d(c) = [1].each { return 1 if c }
    RUBY
  end

  def test_a_def_inside_a_block_is_its_own_scope
    found = scan(<<~RUBY)
      class Q
        define_method(:x) { 1 }
        [1].each do
          def inner(c) = [1].map { next 2 if c; 1 }
        end
        def outer = take(1)
      end
    RUBY
    assert_equal [4], found.defs.keys
    assert_equal [4], found.lines.sort
  end

  def test_text_with_no_next_or_return_is_skipped
    assert_equal Sigfactory::NextValues::NONE, scan("def a = [1].map { _1 }\n")
  end
end
