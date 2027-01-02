# frozen_string_literal: true

require "test_helper"

# Tests for Sigfactory::KeywordSplatRows: expanding `each` over a literal
# array of literal hashes whose parameter is passed only via `**param`.
class KeywordSplatRowsTest < Minitest::Test
  PROBLEM = <<~RUBY
    class Order
      def initialize(name:, tags: nil)
        @name = name
        @tags = tags
      end
    end

    [{ name: "tea" }, { name: "cup", tags: ["gift"] }].each { |row| Order.new(**row) }
  RUBY

  def test_expands_literal_hash_rows_preserving_line_count
    found = Sigfactory::KeywordSplatRows.of({ "lib/order.rb" => PROBLEM })
    rewritten = found.fetch("lib/order.rb")

    assert_equal PROBLEM.lines.size, rewritten.lines.size
    assert_includes rewritten, "Order.new(name: __sf_kw_0_0_0)"
    assert_includes rewritten, "Order.new(name: __sf_kw_0_1_0, tags: __sf_kw_0_1_1)"
    refute_includes rewritten, "**row"
  end

  def test_handles_empty_hash_and_leading_positional_argument
    source = <<~RUBY
      class Box
        def initialize(id, label: nil)
          @id = id
          @label = label
        end
      end

      [{}, { label: "a" }].each { |row| Box.new(1, **row) }
    RUBY

    rewritten = Sigfactory::KeywordSplatRows.of({ "lib/box.rb" => source }).fetch("lib/box.rb")
    assert_includes rewritten, "Box.new(1)"
    assert_includes rewritten, "Box.new(1, label: __sf_kw_0_1_0)"
  end

  def test_avoids_prefix_collision_with_source
    source = "#{PROBLEM}__sf_kw_ = 1\n"
    rewritten = Sigfactory::KeywordSplatRows.of({ "lib/order.rb" => source }).fetch("lib/order.rb")
    assert_includes rewritten, "__sf_kw__0_0_0"
  end

  def test_refuses_unsafe_forms
    cases = {
      "param passed directly" => '[{ name: "a" }].each { |row| log(row); Order.new(**row) }',
      "param mutated" => '[{ name: "a" }].each { |row| row[:tags] = "x"; Order.new(**row) }',
      "param reassigned" => '[{ name: "a" }].each { |row| row = { name: "b" }; Order.new(**row) }',
      "param in hash literal" => '[{ name: "a" }].each { |row| Order.new({ **row }) }',
      "mixed explicit keyword" => '[{ name: "a" }].each { |row| Order.new(tags: "x", **row) }',
      "trailing explicit keyword" => '[{ name: "a" }].each { |row| Order.new(**row, tags: "x") }',
      "variable array" => 'rows = [{ name: "a" }]; rows.each { |row| Order.new(**row) }',
      "string key" => '[{ "name" => "a" }].each { |row| Order.new(**row) }',
      "non-identifier symbol key" => '[{ :"a-b" => "a" }].each { |row| Order.new(**row) }',
      "duplicate key in hash" => '[{ name: "a", name: "b" }].each { |row| Order.new(**row) }',
      "splat inside hash" => 'x = { name: "a" }; [{ **x }].each { |row| Order.new(**row) }',
      "dynamic value expression" => '[{ name: next_name }].each { |row| Order.new(**row) }',
      "nested dynamic array element" => '[{ tags: [next_tag] }].each { |row| Order.new(**row) }',
      "break in block" => '[{ name: "a" }].each { |row| break if flag; Order.new(**row) }',
      "return in block" => '[{ name: "a" }].each { |row| return Order.new(**row) }',
      "binding in block" => '[{ name: "a" }].each { |row| binding; Order.new(**row) }',
      "empty array" => '[].each { |row| Order.new(**row) }',
      "array each overridden" => "class Array\n  def each = self\nend\n#{PROBLEM}",
      "hash to_hash overridden" => "class Hash\n  def to_hash = { name: 'x', tags: 1 }\nend\n#{PROBLEM}",
      "module defining each" => "module M\n  def each = self\nend\n#{PROBLEM}",
      "multiple parameters" => '[{ name: "a" }].each { |row, i| Order.new(**row) }',
      "multiline loop" => "[{ name: \"a\" }].each do |row|\n  Order.new(**row)\nend\n",
      "block local write leaking out" => '[{ name: "a" }].each { |row| x = 1; Order.new(**row) }',
      "block local or-write shared across rows" => '[{ name: "a" }, { name: "b" }].each { |row| n ||= 0; Order.new(**row) }',
      "outer local_variables observation" => "def f\n  [{ name: 'a' }].each { |row| Order.new(**row) }\n  local_variables\nend\n",
      "private :each on Array" => "class Array\n  private :each\nend\n#{PROBLEM}",
      "trailing comma with empty hash" => '[{}, { name: "a" }].each { |row| Order.new(**row,) }',
      "block argument after empty hash" => '[{}, { name: "a" }].each { |row| Order.new(**row, &blk) }',
      "bracket assignment with empty hash" => '[{}, { name: "a" }].each { |row| obj[**row,] = 1 }',
      "predicate symbol key" => '[{ ok?: 1 }].each { |row| Order.new(**row) }',
      "bang symbol key" => '[{ bang!: 1 }].each { |row| Order.new(**row) }',
      "flip flop in block" => '[{ name: "a" }, { name: "b" }].each { |row| Order.new(**row) if ($i == 1)..($i == 2) }',
      "once regex in block" => '[{ name: "a" }, { name: "b" }].each { |row| /#{$n}/o; Order.new(**row) }',
      "caller_locations observation" => "def inner(**kw) = caller_locations(1, 1).first.label\n#{PROBLEM}",
      "TracePoint observation" => "TracePoint.new(:c_call) { |_| }\n#{PROBLEM}"
    }

    cases.each do |why, source|
      assert_empty Sigfactory::KeywordSplatRows.of({ "lib/order.rb" => source }), why
    end
  end

  def test_refuses_when_unread_file_mentions_each_or_to_hash
    texts = { "lib/order.rb" => PROBLEM, "lib/broken.rb" => "def broken(=\n  each\n" }
    assert_empty Sigfactory::KeywordSplatRows.of(texts)
  end
end
