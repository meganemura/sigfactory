# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_attributes"

class MemoAttributesTest < Minitest::Test
  class Actual
    FIELDS = %i[title item]
    attr_accessor(*FIELDS)
  end

  def test_adjacent_symbols
    instance = Actual.new
    instance.item = "changed"
    assert_equal "changed", instance.instance_variable_get(:@item)
    refute instance.respond_to?(:other=)
    source = <<~RUBY
      class Box
        FIELDS = %i[title item]
        attr_accessor(*FIELDS)
        def item; @item ||= Item.new; end
        def other; @other ||= Other.new; end
      end
    RUBY
    rows = MemoAttributes.scan("app/a.rb" => source)
    assert_equal [[:setter], []], rows.map(&:last)
  end

  def test_unknown_expansions_still_block
    ["FIELDS = %i[y]; FIELDS << :x; attr_accessor *FIELDS",
     "FIELDS = %i[y]; attr_writer *OTHER",
     "FIELDS = [dynamic]; attr_writer *FIELDS",
     "FIELDS = %i[y]; attr_accessor :x, *FIELDS",
     "FIELDS = %i[y]; attr_writer *FIELDS; instance_variable_set(key, 1)"].each do |setup|
      source = "class Box; #{setup}; def x; @x ||= Item.new; end; end"
      row = MemoWrites.scan({ "app/a.rb" => source }, nil, MemoAttributes.new).fetch(0)
      assert_includes row.last, :dynamic, setup
    end
  end
end
