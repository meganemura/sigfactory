# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor_parent"

class ConstructorParentTest < Minitest::Test
  def test_hints_are_not_dispatch
    child = "class Child < Base; def initialize(v); super(); @x = v; end; end"
    parent = "class Base; def initialize; @x; freeze; end; end"
    assert_equal({no_header: 1}, ConstructorParent.count([child]))
    assert_equal({"field+freeze+call": 1}, ConstructorParent.count([child, parent]))
    assert_equal({ambiguous: 1}, ConstructorParent.count([child, parent, "class Other::Base; end"]))
    assert_raises(RuntimeError) { ConstructorParent.count(["class"]) }
  end
end
