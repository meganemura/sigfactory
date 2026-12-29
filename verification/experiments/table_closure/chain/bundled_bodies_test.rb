# frozen_string_literal: true

require "minitest/autorun"
require_relative "bundled_bodies"

class BundledBodiesTest < Minitest::Test
  def setup
    premise = Sigfactory::Contracts::Premise.new(gem: "shop",path: "shop.rb",key: "Shop#price@0",bodies: ["good"])
    member = Data.define(:owner,:name,:answered_by).new("Shop","price",nil)
    @rule = Data.define(:premises,:typed,:withdrawn).new([premise],[member],nil)
    @body = Chain::BundledBodies::Body.new("shop","1","shop.rb","Shop#price@0","good","active",nil)
    @token = 'external:[["::Shop",false,"price"],null]'
  end

  def test_body
    check = Chain::BundledBodies.new([@rule],[@body])
    assert_equal :direct,check.status(@token)
    assert_nil check.status(@token.sub("false","true"))
  end

  def test_missing_changed_or_conflicting
    other = @body.with(digest: "other")
    [[],[other],[@body,other],[@body.with(state: "missing")]].each do |rows|
      assert_equal :broken,Chain::BundledBodies.new([@rule],rows).status(@token)
    end
  end
end
