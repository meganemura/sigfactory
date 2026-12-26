# frozen_string_literal: true

require "test_helper"

# Which argument of a fold Ruby takes for the name of a method.
class FoldsTest < Minitest::Test
  def names(text)
    call = Prism.parse(text).value.statements.body.first
    Sigfactory::Folds.names(call.arguments&.arguments || [], call.block).map(&:slice)
  end

  def test_the_one_argument_is_the_name_unless_the_call_is_sure_to_get_a_block
    {
      "list.reduce(:run)" => [":run"], "list.inject(way)" => ["way"], "list.reduce(way, &nil)" => ["way"], "list.reduce(way, &block)" => ["way"],
      "list.reduce(way, &method(:add))" => ["way"], "list.reduce" => [], "list.reduce(&way)" => [], "list.reduce(first) { |a, b| a }" => [],
      "list.reduce(first, &:+)" => [], "list.reduce(first, &->(a, b) { a })" => [], "list.reduce(0, &block)" => ["0"], "list.reduce({}, &block)" => ["{}"], "list.reduce([])" => ["[]"]
    }.each { |text, found| assert_equal found, names(text), text }
  end

  def test_the_second_argument_is_the_name_whatever_block_stands_beside_it
    ["list.reduce(first, way)", "list.reduce(first, way) { nil }", "list.reduce(first, way, &block)", "list.reduce(first, way, &nil)", "list.reduce(first, way, &:+)"].each do |text|
      assert_equal ["way"], names(text), text
    end
  end

  def test_a_splat_may_hold_the_name
    assert_equal ["*list"], names("list.reduce(*list)")
    assert_equal ["*list"], names("list.reduce(*list) { nil }")
    assert_equal ["first", "*list"], names("list.reduce(first, *list) { nil }")
  end

  def test_keywords_that_may_be_empty_are_no_argument
    ["list.reduce(way, **{})", "list.reduce(way, **options)", "list.reduce(way, **nil, **options)", "list.reduce(way, **{}, &nil)"].each do |text|
      assert_equal "way", names(text).first, text
    end
    assert_equal ["first", "way", "**{}"], names("list.reduce(first, way, **{})")
    assert_equal ["key: 1"], names("list.reduce(way, key: 1)")
  end

  # What Ruby itself does with each form, so that the rule above is the one
  # of the Ruby the tests run on.
  def test_ruby_reads_the_name_there
    kept = $VERBOSE
    $VERBOSE = nil
    none = nil
    assert_equal 6, [1, 2, 3].reduce(:+, &none)
    assert_equal 6, [1, 2, 3].reduce(:+, **{})
    assert_equal 7, [1, 2, 3].reduce(1, :+) { nil }
    assert_equal 7, [1, 2, 3].reduce(1, :+, &none)
    assert_nil [1, 2, 3].reduce(:+) { nil }
  ensure
    $VERBOSE = kept
  end
end
