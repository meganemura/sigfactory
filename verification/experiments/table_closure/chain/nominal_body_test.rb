# frozen_string_literal: true

require "minitest/autorun"
require_relative "nominal_body"

class NominalBodyTest < Minitest::Test
  def infer(body,other = "")
    tree = Prism.parse("class Shop; def run; #{body}; end; #{other}; end")
    assert tree.success?
    scan = Chain::NominalBody.new({"modules"=>{},"constants"=>[]},Set.new)
    scan.scan(tree.value)
    scan.index_writes(tree.value)
    key = scan.defs.keys.first
    scan.exits(scan.defs[key].first,key)
  end

  def test_single_write
    assert_equal Set["::Integer"],infer("x = 1; x")
    assert_nil infer("x = 1 if ok; x")
    assert_nil infer("x = 1; items.each { x = nil }; x")
    assert_nil infer("x = 1; binding; x")
    assert_nil infer("x = 1; x = nil; x")
  end

  def test_memo
    assert_equal Set["::Integer"],infer("@x ||= 1")
    assert_nil infer("@x ||= 1","def replace; @x = false; end")
    assert_nil infer("@x ||= 1","def replace; instance_variable_set(name, false); end")
    assert_nil infer("@x ||= 1","attr_writer :x")
  end

  def test_branches
    assert_equal Set["::Integer","nil"],infer("case x; when 1 then 3; end")
    assert_nil infer("case x; when 1 then 3; else unknown; end")
    assert_equal Set["::Integer","nil"],infer("if ok; 1; end")
    assert_nil infer("if ok; 1; else unknown; end")
  end

  def test_returns
    assert_equal Set["bool"],infer("return false if sold; true")
    assert_equal Set["nil","::Integer"],infer("return if sold; 1")
    assert_nil infer("return external if sold; true")
    assert_nil infer("begin; return 1; ensure; return nil; end")
  end
end
