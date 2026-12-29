# frozen_string_literal: true

require "test_helper"
require_relative "../verification/targets/typing_forecast"

class TypingForecastTest < Minitest::Test
  def trial(places, count)
    rows = places.transform_values do |sources|
      sources.map { |source| ["use.rb", 1, "the receiver is untyped", source, nil] }
    end
    TypingForecast.plan({ "places" => rows, "tydy_failed" => 0 }, count)
  end

  def test_a_shared_blocker_only_counts_once_all_sources_are_selected
    a = "app method ::Box#items returns untyped"
    b = "instance variable @key of ::Box"
    places = { "both" => [b, a], "one" => [a, a], "two" => [a], "three" => [b] }
    first = trial(places, 1)
    assert_equal [a], first[:sources]
    assert_equal %w[one two], first[:predictions]
    assert_equal 2, first[:outside_budget]
    assert_equal places.keys.sort, trial(places, 2)[:predictions]
    assert_empty trial({ "both" => [a, b] }, 1)[:sources]
    assert_equal [a, b], trial({ "both" => [a, b] }, 2)[:sources]
  end

  def test_skips_mixed_reasons_and_generated_names
    source = "parameter item of ::Box#add"
    result = trial({ "real" => [source], "mixed" => [source, "self"], "empty" => [],
                     "view" => ["instance variable @item of ::Sigfactory::Views::Box"] }, 4)
    assert_equal ["real"], result[:predictions]
    assert_equal 3, result[:skipped]
    assert_nil TypingForecast.required([["use.rb", 1, "a template names add", source]])
    assert_raises(ArgumentError) { trial({}, 0) }
    assert_raises(ArgumentError) { TypingForecast.plan({ "tydy_failed" => 1 }, 1) }
  end
end
