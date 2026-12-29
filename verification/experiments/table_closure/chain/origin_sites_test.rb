# frozen_string_literal: true

require "minitest/autorun"
require_relative "origin_sites"

class OriginSitesTest < Minitest::Test
  def trace(body,other = "")
    scan = Chain::OriginSites.new
    scan.scan(Prism.parse("class Shop; def sell; #{body}; end; #{other}; end").value)
    key = scan.defs.keys.first
    roles = { scan.method_id(key) => [:literal],scan.field(key,:@item) => [:literal] }
    scan.trace(roles,{}).first.values
  end

  def test_identity_and_writes
    assert_equal [2],trace("@item = 1").tally.values
    assert_equal [1,1],trace("@item = 1; 1").tally.values
    assert_equal 1,trace("@item = 1","def reset; @item = 2; end").size
    assert_empty trace("return 2 if ready?; @item = 1")
    assert_empty trace("eval(code); @item = 1")
  end

  def test_cycles_do_not_seed_origins
    assert_equal({a: 1, b: 1}, Chain::OriginSites.resolve({a: 1},{b: :a,c: :d,d: :c}))
  end
end
