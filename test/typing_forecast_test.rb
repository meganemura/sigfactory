# frozen_string_literal: true

require "test_helper"
require_relative "../verification/targets/typing_forecast"
load File.expand_path("../bin/typing-list", __dir__) unless defined?(TypingList)

class TypingForecastTest < Minitest::Test
  def trial(places, count, inventory: nil)
    rows = places.transform_values do |sources|
      sources.map { |source| ["use.rb", 1, "the receiver is untyped", source, nil] }
    end
    TypingForecast.plan({ "places" => rows, "tydy_failed" => 0 }, count, inventory:)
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
    assert_equal [a, b], trial(places, 2)[:requirements].fetch("both")
    assert_equal({ "one" => [a], "two" => [a] }, first[:requirements])
    assert_empty trial({ "both" => [a, b] }, 1)[:sources]
    assert_equal [a, b], trial({ "both" => [a, b] }, 2)[:sources]
  end

  def test_every_required_source_must_be_a_missing_slot
    inventory = { "counts" => { "untyped" => 3 }, "files" => { "box.rb" => [
      { "subject" => "Box#items", "missing" => [{ "slot" => ["result"] }] },
      { "subject" => "Box.put", "missing" => [{ "slot" => ["key", "item"], "name" => "item" }] },
      { "subject" => "Box @key", "missing" => [{ "slot" => ["ivar", "@key"] }] }
    ] } }
    item = "parameter item of ::Box.put"
    places = { "a" => [item, "app method ::Box#items returns untyped", "instance variable @key of ::Box"],
               "b" => [item, "app method ::Box.put returns untyped"], "c" => ["parameter item of ::Box#put"] }
    report = trial(places, 3, inventory:)
    assert_equal ["a"], report[:predictions]
    assert_equal 2, report[:excluded_by_inventory]
    id = report[:evidence].fetch(item).first.fetch("gap").fetch("id")
    note = { "skip" => "caller", "why" => "No matching caller" }
    batch = TypingList.next_batch(inventory, { id => note })
    assert_equal 1, batch[:skipped]
    assert_equal ["Box#items", "Box @key"], batch[:batch].map { _1.fetch("subject") }
    assert_nil trial(places, 3)[:evidence]
    assert_raises(ArgumentError) { trial(places, 3, inventory: inventory.merge("counts" => { "untyped" => 2 })) }
    assert_nil trial(places, 3)[:excluded_by_inventory]
    assert_raises(ArgumentError) { trial(places, 3, inventory: inventory.merge("provisional" => true)) }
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
