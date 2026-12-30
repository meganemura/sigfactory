# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "sigfactory/value_coverage"

class ValueCoverageTest < Minitest::Test
  Coverage = Sigfactory::ValueCoverage

  def place(kind, state = "typed", type = "::Order") = Coverage::Place.new(kind: kind, state: state, type: type)

  FILES = [
    ["call", "typed", "::Order"], ["call", "typed", "::Sigfactory::_Needs_total"], ["call", "partial", "::Array[untyped]"],
    ["call", "untyped", "untyped"], ["call", "void", "void"], ["call", "unchecked", nil],
    ["constant", "typed", "singleton(::Order)"], ["constant", "typed", "::Integer"], ["constant", "untyped", "untyped"],
    ["literal", "typed", "::Integer"], ["collection_literal", "partial", "::Array[untyped]"], ["lambda_literal", "typed", "::Proc"]
  ].freeze

  def test_only_typed_places_are_in_the_share_and_every_place_is_counted
    report = Coverage.measure({ "app/a.rb" => FILES.map { place(*_1) } })
    assert_equal [2, 8, 25.0], report.values_at("typed", "total", "percentage")
    assert_equal({ "typed" => 1, "interface" => 1, "partial" => 1, "untyped" => 1, "void" => 1, "unchecked" => 1 }, report.dig("kinds", "call"))
    assert_equal %w[class_name literal collection_literal lambda_literal], report["apart"].keys
    assert_equal [3, 9], report["with_class_names"].values_at("typed", "total")
    assert_equal [1, 6], report["without_constants"].values_at("typed", "total")
  end

  def test_an_interface_of_any_name_is_no_type
    ["::_Reads", "::_Reads?", "::Array[::Desk::_Reads]", "(::Integer | ::_ToInt)", "::Sigfactory::_Answers_Desk_tidy[Answer]", "_ToS", "(::Object & ::_Reads)", "(::Array[::_Reads] & ::_ToS)", "(::Order | (::Object & ::_Reads))", "::_Reads(1)"].each do |type|
      assert_equal 0, Coverage.measure({ "a.rb" => [place("call", "typed", type)] })["typed"], type
    end
    [":_Reads", "\"_Reads\"", "{ _Reads: ::Integer }", "::Snake_Case", "::Order::Line_Item", "::_order", "(::Order & ::Order::_Unsaved)", "(::Order & ::_Reads)?"].each do |type|
      assert_equal 1, Coverage.measure({ "a.rb" => [place("call", "typed", type)] })["typed"], type
    end
  end

  def test_a_literal_is_what_its_text_says
    assert_equal 1, Coverage.measure({ "a.rb" => [place("literal", "typed", "(::Integer | ::_ToInt)")] }).dig("apart", "literal", "typed")
  end

  def test_the_share_is_rounded_down
    places = Array.new(19_999) { place("call") } << place("call", "untyped", "untyped")
    assert_equal 99.99, Coverage.measure({ "a.rb" => places })["percentage"]
  end

  def test_what_is_left_out_is_said
    report = Coverage.measure({ "app/b.rb" => nil, "app/a.rb" => [place("call")] }, templates: 1)
    assert_equal ["app/b.rb"], report["unread"]
    assert_equal <<~TEXT, Coverage.table(report)
      Value coverage: 100.00% (1/1 places)
        calls: 1 typed
        with the names of classes: 100.00% (1/1 places); without any constant: 100.00% (1/1 places)
        not read, so not counted: app/b.rb
        not counted: 1 template
    TEXT
  end

  # A newer checker may give a kind or a state that is not known here. It
  # stays in the count, and a state never becomes a type.
  def test_an_unknown_kind_and_an_unknown_state_are_counted
    report = Coverage.measure({ "app/a.rb" => [place("call"), place("spell", "guessed")] })
    assert_equal [1, 2], report.values_at("typed", "total")
    assert_equal 1, report.dig("kinds", "spell", "unchecked")
    assert_includes Coverage.table(report), "  spell: 0 typed, 1 unchecked\n"
  end

  def test_no_number_where_nothing_could_be_counted
    assert_equal "Value coverage: N/A (needs scarp 0.4.11 or later)\n", Coverage.table(Coverage.measure(nil))
    empty = Coverage.measure({ "app/b.rb" => nil })
    assert_nil empty["percentage"]
    assert_equal "Value coverage: N/A (0/0 places; no places in these files)\n  not read, so not counted: app/b.rb\n", Coverage.table(empty)
  end

  GEM = {
    "till.gemspec" => "Gem::Specification.new { |s| s.name = \"till\"; s.version = \"0.1\"; s.files = [] }\n",
    "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "lib/till.rb" => "class Till\n  LIMIT = 3\n  def limit = LIMIT\n  def ring(coupon) = coupon\n  def pick(rows, other) = rows ? 1 : other\nend\n",
    "lib/desk.rb" => "class Desk\n  def till = Till.new\nend\n"
  }.freeze

  # Counted by hand: LIMIT, `Till.new`, and `rows ? 1 : other`, which is no
  # place of its own, with three parameters and their reads. `Till` is the
  # name of a class, and 3 and 1 are literals. A plain project gives LIMIT no
  # type, since code outside it may change the constant.
  def test_stats_prints_what_a_person_counts
    skip "needs a scarp that lists places" unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.flags.include?("--values")

    Dir.mktmpdir do |dir|
      GEM.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), text) }
      status, out, err = Shop.sigfactory(dir, "stats", "--json")
      assert_equal 0, status, err
      report = JSON.parse(out).fetch("value_coverage")
      kinds = report["kinds"].transform_values { |row| row.values.sum }
      assert_equal({ "call" => 1, "constant" => 1, "local_read" => 3, "parameter" => 3 }, kinds)
      assert_equal({ "class_name" => 1, "literal" => 2 }, report["apart"].transform_values { _1.values.sum })
      assert_equal 1, report.dig("kinds", "call", "typed")
      assert_equal 1, report.dig("kinds", "constant", "untyped")

      _, out, = Shop.sigfactory(dir, "stats", "--json", "lib/desk.rb")
      assert_equal [1, 1], JSON.parse(out).fetch("value_coverage").values_at("typed", "total")
      _, text, = Shop.sigfactory(dir, "stats")
      assert text.start_with?("Value coverage: "), text
    end
  end

  def test_a_file_that_is_no_ruby_is_named
    skip "needs a scarp that lists places" unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.flags.include?("--values")

    Dir.mktmpdir do |dir|
      GEM.merge("lib/bad.rb" => "class Bad\n  def x(\nend\n").each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), text) }
      _, out, err = Shop.sigfactory(dir, "stats", "--json")
      assert_equal ["lib/bad.rb"], JSON.parse(out).dig("value_coverage", "unread"), err
    end
  end
end
