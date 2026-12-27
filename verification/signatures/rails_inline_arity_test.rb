# frozen_string_literal: true

require "minitest/autorun"
require_relative "rails_inline_arity"

class RailsInlineArityTest < Minitest::Test
  CORE = RailsInline::CoreArity.new

  def test_a_method_type_can_parse_and_still_apply_class_to_an_argument
    report = CORE.report(["() -> Class", "[T] (Class[T]) -> T"])
    assert_equal 2, report[:checked]
    assert_equal [{index: 1, name: "::Class", given: 1, min: 0, max: 0}], report[:issues]
  end

  def test_default_parameters_and_absolute_names
    report = CORE.report(["(::Enumerator[String], Enumerator[Integer, String]) -> ::Enumerator"])
    assert_equal 6, report[:checked]
    assert_equal [{index: 0, name: "::Enumerator", given: 0, min: 1, max: 2}], report[:issues]
  end

  def test_checks_arguments_inside_unknown_types_blocks_and_bounds
    report = CORE.report(["[T < Array[String, Integer]] (Widget[Hash[String]]) { (T) -> Array } -> Widget::Class[T]"])
    assert_equal 2, report[:unknown]
    assert_equal 6, report[:checked]
    assert_equal [["::Array", 0], ["::Array", 2], ["::Hash", 1]], report[:issues].map { [_1[:name], _1[:given]] }.sort
  end

  def test_singletons_do_not_take_the_instance_type_parameters
    types = %w[Array Hash Enumerable Enumerator].map { "() -> singleton(#{_1})" }
    assert_equal({checked: 0, unknown: 0, skipped: 0, issues: []}, CORE.report(types))
    report = CORE.report(["(singleton(Array)) -> Hash[singleton(Array)]"])
    assert_equal 1, report[:checked]
    assert_equal ["::Hash"], report[:issues].map { _1[:name] }
  end

  def test_bad_syntax_does_not_hide_another_overload
    report = CORE.report(["(", "() -> Hash[Integer]"])
    assert_equal 1, report[:skipped]
    assert_equal [1], report[:issues].map { _1[:index] }
  end
end
