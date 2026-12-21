# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoOptionalTest < Minitest::Test
  class Box
    Item = Data.define(:input)

    def item(input = nil)
      @item ||= Item.new(input)
    end
  end

  def test_binding_and_cached_hit
    assert_nil Box.new.item.input
    assert_nil Box.new.item(nil).input
    box = Box.new
    first = box.item(false)
    assert_equal false, first.input
    assert_same first, box.item("ignored")
    assert_same first, box.item
  end

  def test_optional_only
    source = "class Box; def item(input = nil); @item ||= Item.new(input); end; end"
    rbs = "class ::Box\n  @item: ::Item\n  def item: (?untyped input) -> ::Item\nend"
    row = Sigfactory::Results::Assignment.new(path: "box.rb", line: 1, name: "@item", within: "item",
      owner: "::Box", type: "::Item", singleton: false, built: false, input: nil)
    check = ->(text, sig) { MemoConstructor.check(text, "box.rb", sig, :item, [row]) }
    assert check.call(source, rbs)
    ["input", "input = false", "input: nil", "input = nil, more = nil"].each do |params|
      assert_raises(ArgumentError) { check.call(source.sub("input = nil", params), rbs) }
    end
    ["", "untyped input", "?untyped input, ?untyped more"].each do |params|
      assert_raises(ArgumentError) { check.call(source, rbs.sub("?untyped input", params)) }
    end
    assert_raises(ArgumentError) { check.call(source.sub("new(input)", "new(input || (return nil))"), rbs) }
  end
end
