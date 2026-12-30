# frozen_string_literal: true

require "minitest/autorun"
require "json"
require "tmpdir"
require_relative "slots"

# The slots of a results file: each kind counted, a refusal counted as its
# own cause, and a slot that lost its type to another slot counted under
# that slot's cause, alone only when nothing else holds it.
class SlotsTest < Minitest::Test
  RESULTS = {
    "methods" => [
      { "owner" => "::A", "name" => "typed", "singleton" => false, "type" => "::Integer" },
      { "owner" => "::A", "name" => "made", "singleton" => false, "reason" => "the checker read no def of it, as with define_method or a file the check does not read, so sigfactory leaves its result untyped" },
      { "owner" => "::A", "name" => "uses", "singleton" => false, "reason" => "the value its body ends with (`made + 1`) is untyped because the result of `made` on line 3 is untyped (the def at app/a.rb:2), so sigfactory leaves its result untyped" },
      { "owner" => "::A", "name" => "outside", "singleton" => false, "reason" => "the value its body ends with (`request.path`) is untyped because the result of `request.path` on line 5 is untyped (the def at app/a.rb:4), so sigfactory leaves its result untyped" },
    ],
    "variables" => [
      { "owner" => "::A", "name" => "@x", "reason" => "instance_variable_set at app/a.rb:9 writes @x on an object the checker does not follow, so sigfactory leaves it untyped" },
      { "owner" => "::AView", "name" => "@x", "reason" => "A leaves @x untyped, so sigfactory leaves it untyped" },
    ],
    "parameters" => [
      { "owner" => "::A", "method" => "uses", "parameter" => "n", "type" => "::Integer" },
    ],
  }.freeze

  def test_a_slot_known_by_its_needs_is_counted_apart_and_keeps_its_cause
    row = { "owner" => "::A", "method" => "f" }
    report = Slots.report({ "parameters" => [
      row.merge("parameter" => "x", "type" => "::Integer"),
      row.merge("parameter" => "y", "reason" => "a call of send at a.rb:1 names its method at run time", "interface" => "::A::_Needs_label"),
      row.merge("parameter" => "z", "type" => "::A::_Needs_label", "reason" => "a call of send at a.rb:1 names its method at run time")
    ] })

    assert_equal [3, 1, 2], report.values_at("total", "typed", "interface")
    assert_equal 2, report["causes"].sum { _1["untyped"] }
  end

  # What the public document counts by names no method of the app, and a
  # slot that two library methods hold is held by one cause there.
  def test_the_public_causes_hold_no_name
    lost = ->(name) { "the value its body ends with (`#{name}`) is untyped because the result of `#{name}` on line 5 is untyped (the def at app/a.rb:4), so sigfactory leaves its result untyped" }
    rows = [["one", lost.("path")], ["two", lost.("query")], ["both", "Parcel weighs 3 kg"]].map { |name, reason| { "owner" => "::A", "name" => name, "reason" => reason } }
    report = Slots.report({ "methods" => rows })
    assert_equal ["library method with no type: path", "library method with no type: query", "other: Parcel weighs N kg"], report["causes"].map { _1["cause"] }.sort
    assert_equal [[Slots::LIBRARY, 2, 2], [Slots::OTHER, 1, 1]], report["public_causes"].map(&:values)
    assert_empty report["public_causes"].map { _1["cause"] } - Slots::PUBLIC
  end

  def test_a_result_nobody_reads_is_typed_with_a_count_of_its_own
    rows = %w[void ::Integer].map.with_index { |type, at| { "owner" => "::A", "name" => "m#{at}", "type" => type } }
    report = Slots.report({ "methods" => rows })
    assert_equal [2, 2, 1], report.values_at("total", "typed", "void")
    assert_equal 1, report["by_kind"]["results"]["void"]
  end

  def test_a_class_that_only_db_defines_has_no_slots
    Dir.mktmpdir do |dir|
      { "db/migrate/1_add.rb" => "class AddTitle < Base\n  class Row\n  end\nend\nclass Book\nend\nmodule Old\n  class ::Top\n  end\nend",
        "app/models/book.rb" => "class Book\nend" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      rows = %w[::AddTitle ::AddTitle::Row ::Top ::Book ::Made].map { { "owner" => _1, "name" => "x", "singleton" => false } }
      left = Slots.without_db({ "methods" => rows, "variables" => rows }, dir)
      assert_equal %w[::Book ::Made], left["methods"].map { _1["owner"] }
      assert_equal %w[::Book ::Made], left["variables"].map { _1["owner"] }
      assert_empty left["parameters"]
    end
  end

  def test_counts_and_causes
    report = Slots.report(RESULTS)
    assert_equal 7, report["total"]
    assert_equal 2, report["typed"]
    assert_equal({ "results" => { "total" => 4, "typed" => 1, "interface" => 0, "void" => 0 }, "parameters" => { "total" => 1, "typed" => 1, "interface" => 0 }, "ivars" => { "total" => 2, "typed" => 0, "interface" => 0 } }, report["by_kind"])
    causes = report["causes"].to_h { [_1["cause"], [_1["untyped"], _1["freed_alone"]]] }
    assert_equal [2, 2], causes.fetch("def the checker does not read (define_method, unread file)")
    assert_equal [2, 2], causes.fetch("instance_variable_set on an object the checker does not follow")
    assert_equal [1, 1], causes.fetch("library method with no type: path")
    assert_nil report["gamma"]
    assert_equal Slots::NO_GAMMA, report.dig("reasons", "gamma")
  end

  def test_a_slot_held_by_two_causes_is_freed_by_neither_alone
    results = {
      "methods" => [
        { "owner" => "::A", "name" => "m", "singleton" => false, "reason" => "the checker read no def of it, so sigfactory leaves its result untyped" },
        { "owner" => "::B", "name" => "m", "singleton" => false, "reason" => "a local it reads is written again in a block (…), so sigfactory leaves its result untyped" },
        { "owner" => "::C", "name" => "both", "singleton" => false, "reason" => "the value its body ends with (`x.m`) is untyped because the result of `m` on line 2 is untyped (the def at app/c.rb:1), so sigfactory leaves its result untyped" },
        { "owner" => "::D", "name" => "m", "singleton" => false, "reason" => "a local it reads holds a value the checker typed while a part of it is untyped (the def at app/d.rb:1), so the type the local carries leaves that part out, so sigfactory leaves its result untyped" },
      ],
    }
    causes = Slots.report(results)["causes"].to_h { [_1["cause"], [_1["untyped"], _1["freed_alone"]]] }
    assert_equal [2, 1], causes.fetch("def the checker does not read (define_method, unread file)")
    assert_equal [2, 1], causes.fetch("local written again in a block, loop, or rescue")
    # A local that holds a partly untyped value is its own cause, and
    # holds both too, through the call of m.
    assert_equal [2, 1], causes.fetch("local holding a partly untyped value")
  end
  # With gamma_split.rb's split, a typed method result is unconditional or
  # conditional by its key, and every other typed slot is unsplit.
  def test_gamma_from_a_split
    split = { "methods" => { "unconditional" => [], "conditional" => [{ "method" => "::A#typed", "gamma" => ["H"] }] } }
    report = Slots.report(RESULTS, split)
    assert_equal({ "unconditional" => 0, "conditional" => 1, "unsplit" => 1 }, report["gamma"])
    assert_equal Slots::UNSPLIT, report.dig("reasons", "gamma")
  end
  # With the rounds ledger, a slot reaches every untyped slot its def read,
  # not only the one name its reason gives, so it is freed by neither of
  # two causes alone.
  def test_links_from_the_ledger
    results = {
      "methods" => [
        { "owner" => "::A", "name" => "m", "singleton" => false, "reason" => "the checker read no def of it, so sigfactory leaves its result untyped" },
        { "owner" => "::B", "name" => "n", "singleton" => false, "reason" => "a local it reads is written again in a block (…), so sigfactory leaves its result untyped" },
        { "owner" => "::C", "name" => "both", "singleton" => false, "reason" => "the value its body ends with (`a.m + b.n`) is untyped because the result of `m` on line 2 is untyped (the def at app/c.rb:1), so sigfactory leaves its result untyped" },
      ],
    }
    ledger = Slots.ledger("row_id\tlayer\tassumes\tdeps\tkind\ttype\treason\nm:::C#both\t0\t\tm:::A#m,m:::B#n,sig:::Integer#+\tmethod\t\t\n")
    text = Slots.report(results)["causes"].to_h { [_1["cause"], _1["freed_alone"]] }
    read = Slots.report(results, nil, ledger)["causes"].to_h { [_1["cause"], _1["freed_alone"]] }
    assert_equal 2, text.fetch("def the checker does not read (define_method, unread file)")
    assert_equal 1, read.fetch("def the checker does not read (define_method, unread file)")
    assert_equal 1, read.fetch("local written again in a block, loop, or rescue")
  end
end
