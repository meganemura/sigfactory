# frozen_string_literal: true

require "test_helper"
require "sigfactory/literal_ends"
require "hegel"

# Which defs give one of a few symbols or integers written there, and which
# of them a new line of the checker takes back, as Workspace asks it.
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

  def test_a_new_line_takes_back_the_methods_its_def_calls_that_it_names
    way, side = found("way", ":asc", ":desc"), found("side", ":left", ":right")
    scope = ->(*names) { L::Scope.new(lines: 1..2, names: names.to_set, silent: false) }
    said = "Cannot pass a value of type `:other` as an argument of type `(:asc | :desc)`"
    assert_equal [way], L.blamed(said, scope.("way", "side"), [way, side])
    assert_equal [side], L.blamed("Type `bot` does not have method `x`", scope.("side"), [way, side])
    assert_equal [way], L.blamed(said, nil, [way, side])
    assert_equal [way, side], L.blamed("no", scope.("other"), [way, side])
  end

  def test_a_scope_with_a_for_or_an_ensure_is_silent
    scopes = L.scopes("way\ndef a = way\ndef b\n  for x in [side] do end\nend\ndef c\n  side\nensure\n  1\nend\n")
    assert_equal [[1, false], [2, false], [3, true], [6, true]], scopes.map { [_1.lines.begin, _1.silent] }.sort
    assert_equal [%w[way], %w[way], %w[side], %w[side]], scopes.sort_by { _1.lines.begin }.zip([1, 2, 3, 6]).map { |each, _| each.names.to_a }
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
