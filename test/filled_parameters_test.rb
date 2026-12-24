# frozen_string_literal: true

require_relative "test_helper"

# Which values may fill a type parameter of a call's result.
class FilledParametersTest < Minitest::Test
  NONE = { positionals: [], splat: nil, keywords: [], keyword_splat: false, block: false }.freeze

  def filled?(type, **open)
    Sigfactory::FilledParameters.any?(RBS::Parser.parse_method_type(type), Sigfactory::FilledParameters::Open.new(**NONE, **open))
  end

  def test_a_positional_counts_where_its_parameter_names_the_result
    assert filled?("[T] (T, ?T) -> T", positionals: [1])
    assert filled?("[T] (Integer, *T) -> Array[T]", positionals: [4])
    assert filled?("[T] (T, Integer, ?String, T) -> T", positionals: [2])
    refute filled?("[T, S] (T, ?S) -> T", positionals: [1])
    refute filled?("(Integer) -> Integer", positionals: [0])
  end

  def test_a_splat_reaches_every_parameter_from_its_place
    assert filled?("[T] (Integer, ?T) -> T", splat: 1)
    refute filled?("[T] (T, ?Integer) -> T", splat: 1)
  end

  def test_keywords_count_by_name_and_a_splat_of_them_as_any
    type = "[T] (T, ?size: T, ?name: String) -> T"
    assert filled?(type, keywords: ["size"])
    refute filled?(type, keywords: ["name"])
    assert filled?(type, keyword_splat: true)
    assert filled?("[T] (T, **T) -> T", keywords: ["other"])
    assert filled?("[T] (T, ?T) -> T", keywords: ["other"])
  end

  def test_a_block_counts_by_what_it_gives
    assert filled?("[T] (T) { () -> T } -> T", block: true)
    refute filled?("[T] (T) { (T) -> void } -> T", block: true)
    refute filled?("[T] (T) -> T", block: true)
  end

  def test_a_method_that_takes_anything_says_nothing
    refute filled?("(?) -> Integer", positionals: [0])
  end
end
