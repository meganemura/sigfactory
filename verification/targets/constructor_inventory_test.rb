# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "constructor_inventory"

class ConstructorInventoryTest < Minitest::Test
  def scan(source)
    ConstructorInventory.scan("sample.rb", source).map { _1.drop(1) }
  end

  def test_scan_keeps_same_line_and_nested_sites_and_ignores_non_calls
    assert_equal [[1, 1, []], [1, 0, %w[username doc_path]], [1, 1, []]],
      scan('A.new(k.new(username: u, doc_path: d)); new({username: u}); render :new # x.new')
  end

  def test_unknown_shapes_cannot_disappear
    ["a.new(*args)", "b.new(**keys)", "def f(...); new(...); end",
     "new(x: 1, x: 2)", "x.new("].each do |source|
      assert_raises(RuntimeError, source) { scan(source) }
    end
  end

  def test_missing_source_is_not_an_empty_inventory
    Dir.mktmpdir do |dir|
      assert_raises(RuntimeError) { ConstructorInventory.read(dir) }
    end
  end
end
