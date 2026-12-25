# frozen_string_literal: true

require "test_helper"
require "sigfactory/any_value"

# What a flag of the method says of the other parameters, and how it is
# written as overloads.
class InterfaceFlagsTest < Minitest::Test
  Interfaces = Sigfactory::Interfaces

  # The overloads of the method m of a class with this def.
  def overloads(text, everyone: %w[to_s nil?], any: false)
    text = "class Q\n#{text}\nend\n"
    known = Interfaces::Known.new(open: {}, families: { "::Q#m" => [] }, typed: Set.new, everyone: ->(name) { everyone.include?(name) }, null: ->(name) { everyone.include?(name) }, falsy: ->(_) { false }, later: Set.new, makes: Set.new)
    needs = Sigfactory::Needs.new({ "q.rb" => text }, ->(_, _) { [] })
    any = any ? Sigfactory::AnyValue.new(needs.methods, ->(_, _) { [] }, everyone: known.everyone) : nil
    rows, = Interfaces.candidates(needs, known, any)
    decisions = rows.map(&:decision)
    @rows = rows
    Interfaces.overloads(decisions, Interfaces.names(decisions)).map do |each|
      [each.types.transform_values { _1.gsub("::Sigfactory::_Needs_", "") }, *([each.passed] if each.passed), *(["alone"] if each.alone)]
    end
  end

  def test_a_flag_splits_what_the_body_asks
    # More where it is true.
    assert_equal [[{ "x" => "size", "long" => "(false | nil)" }], [{ "x" => "size_and_title" }], [{}, "alone"]],
                 overloads("def m(x, long: false)\nx.size\nx.title if long\nend")
    # Nothing where it is not true, which leaves the body as it was.
    assert_equal [[{ "long" => "(false | nil)" }], [{ "x" => "title" }]], overloads("def m(x, long = nil) = (x.title if long)")
    # More where it is not true, and a call has to pass a true one.
    assert_equal [[{ "x" => "size", "short" => "true" }, "short"], [{ "x" => "size_and_title" }], [{}, "alone"]],
                 overloads("def m(x, short: false)\nx.size\nx.title unless short\nend")
    # One thing or the other, so a value that is not known asks for both.
    assert_equal [[{ "x" => "size", "long" => "(false | nil)" }, "long"], [{ "x" => "title", "long" => "true" }, "long"], [{ "x" => "size_and_title" }], [{}, "alone"]],
                 overloads("def m(x, long: @long) = long ? x.title : x.size")
    # nil goes where the body asks it for nothing.
    assert_equal [[{ "x" => "title?", "long" => "true" }, "long"], [{ "x" => "title" }], [{}, "alone"]],
                 overloads("def m(x, long)\nreturn if x.nil? && long\nx.title\nend")
  end

  # Where one truth takes any value, that is said, and what it calls.
  def test_one_truth_that_takes_any_value
    # The checkers take the first of top and untyped for the two together, so
    # the overload for the body comes first.
    assert_equal [[{ "long" => "top" }, "alone"], [{ "x" => "top", "long" => "(false | nil)" }], [{ "x" => "title", "long" => "top" }]], overloads("def m(x, long = nil) = (x.title if long)", any: true)
    assert_equal [[{ "long" => "top" }, "alone"], [{ "x" => "to_s", "long" => "(false | nil)" }], [{ "x" => "title", "long" => "top" }]], overloads("def m(x, long = nil) = long ? x.title : x.to_s", any: true)
    assert_equal [["title"], ["title"]], [@rows.fetch(0).decision.asks, @rows.fetch(0).cases.fetch("true")]
  end

  def test_what_says_no_more_is_left_as_it_is
    ["def m(x, long: false) = x.title", "def m(x, long: false)\nlong = 1\nx.title if long\nend", "def m(x, a = 1, long = false) = (x.title if long)", "def m(x, long: false) = (x.to_s if long)",
     "def m(x, long: false) = (long.size; x.title if long)"].each { assert_empty overloads(_1), _1 }
  end

  def test_a_row_keeps_what_every_way_asks
    overloads("def m(x, long: false)\nx.size\nx.title if long\nend")
    row = @rows.fetch(0)
    assert_equal [%w[size title], { "false" => %w[size], "true" => %w[size title] }, "long"], [row.decision.asks, row.cases, row.flag]
    # A caller that is not sure takes the flag away, and not the rest.
    left, gone = Interfaces.settle([row], { row => "why" }, {})
    assert_equal [[%w[size], [], nil]], left.map { [_1.decision.asks, _1.decision.given, _1.flag] }
    assert_empty gone
  end
  # The calls give the flag its class, and the overload that takes any flag
  # is held to it.
  def test_a_flag_keeps_the_class_that_its_callers_give
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "lib"))
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(root, "lib/shelf.rb"), "class Shelf\n  def initialize = @size = 1\n  def go(list) = caption(list, @size > 1)\n  private def caption(any, long) = (any.title if long)\nend\n")
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      written = File.read(File.join(root, "sig/sigfactory/shelf.rbs"))
      assert_includes written, "(top any, (false | nil) long)"
      assert_includes written, "(::Sigfactory::_Needs_title any, bool long)"
    end
  end
end
