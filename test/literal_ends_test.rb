# frozen_string_literal: true

require "test_helper"
require "sigfactory/ends/literal_ends"
require "hegel"

# Which defs give one of a few symbols or integers written there, and the
# union of them, as Workspace asks it.
class LiteralEndsTest < Minitest::Test
  include Hegel::Syntax::Methods
  L = Sigfactory::LiteralEnds

  def values(text) = L.scan(text).to_h { [_1.name, _1.values + (_1.nils ? ["nil"] : [])] }
  def found(name, *values) = L::Found.new(line: 1, name: name, of: "::Symbol", values: values, nils: false)

  def test_the_defs_whose_every_exit_is_a_symbol_or_an_integer
    assert_equal({ "way" => %w[:asc :desc], "early" => %w[-1 2], "maybe" => %w[:a :b? nil], "stops" => %w[:a :b] }, values(<<~RUBY))
      def way = up? ? :asc : :desc
      def early
        return 2 if done?
        -1
      end
      def maybe
        case one
        when 1 then (:a)
        when 2 then :b?
        end
      end
      def stops
        if one then :a
        elsif two then :b
        else raise ArgumentError
        end
      end
    RUBY
  end

  def test_a_def_with_another_exit_is_left_out
    [
      ":a", "x ? :a : :a", "x ? \"a\" : \"b\"", "x ? :a : 1", "x ? :a : other", "x ? :a : :\"b c\"", "x ? :a : :\"\\u00e9\"", "x ? :a : :+",
      "return :c, :d if x\n  y ? :a : :b", "each { return _1 }\n  x ? :a : :b", "x ? :a : :b\nrescue\n  :c", "x ? :a : (raise { 1 })", "x ? :a : self.raise"
    ].each { |body| assert_empty(values("def way\n  #{body}\nend\n"), body) }
  end

  def test_the_union_stands_in_place_of_the_class_alone
    way = found("way", ":asc", ":desc")
    assert_equal ":asc | :desc", L.union(way, "::Symbol")
    assert_equal ":asc | :desc | nil", L.union(way.with(nils: true), "::Symbol | nil")
    [nil, "untyped", "::Symbol | nil", "::Integer", "::Array[::Symbol]"].each { assert_nil L.union(way, _1) }
  end

  # Any choice between symbols, however it nests, gives exactly them.
  def test_any_nest_of_branches_gives_the_symbols_written_in_it
    Hegel.test do |tc|
      names = tc.draw(arrays(sampled_from(%w[a b c d e]), min_size: 1, max_size: 6))
      body = names.drop(1).reduce(":#{names.first}") { |text, name| tc.draw(booleans) ? "(x ? #{text} : :#{name})" : "(if x then :#{name} else #{text} end)" }
      wanted = names.uniq.sort.map { ":#{_1}" }
      assert_equal(wanted.size > 1 ? { "way" => wanted } : {}, values("def way = #{body}\n"))
    end
  end
end
