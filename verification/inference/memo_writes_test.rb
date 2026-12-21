# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_writes"

class MemoWritesTest < Minitest::Test
  def test_alternate_writes
    cases = {
      "@x = nil" => [], "@x = false" => [:direct], "@x, @y = pair" => [:direct],
      "attr_writer :x" => [:setter], "attr_accessor :x" => [:setter],
      "instance_variable_set(:@x, 3)" => [:reflective],
      "instance_variable_set(key, 3)" => [:dynamic],
      "attr_writer :y" => [], "@y = 1" => []
    }
    rows = cases.map do |statement, expected|
      row = MemoWrites.scan("app/a.rb" => "class A; def x; @x ||= Model.new; end; end",
                            "lib/b.rb" => "class A; #{statement}; end").fetch(0)
      assert_equal expected, row.last, statement
      assert_equal 1, row[3] if statement == "@x = nil"
      row
    end
    MemoWrites.check(rows)
  end
end
